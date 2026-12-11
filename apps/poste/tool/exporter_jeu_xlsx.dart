// L'EXPORT EN XLSX DES DONNÉES CHIFFRÉES DU JEU (Direction, 24/11/2026) : tarifs, catalogues, grilles, assureurs, garanties, produits, emplacements…
//
// Tourne SOUS FLUTTER (le magasin du poste importe `package:flutter`), depuis `apps/poste` (`TZ=UTC` n'est plus nécessaire : l'horodatage de l'archive
// est posé en UTC par `ecrireClasseur`, mêmes octets sous tout fuseau ; vérifié le 01/12/2026 en UTC+1, les 29 classeurs et LISEZ-MOI.md identiques) :
//
//   SIGH_EXPORT_SORTIE=../../docs/donnees-livrees flutter test tool/exporter_jeu_xlsx.dart
//
// Lit `assets/donnees/jeu/*.json` (le jeu COMPLET du dépôt, fictif ou pseudonymisé) et écrit un classeur par domaine, plus `LISEZ-MOI.md`. DÉTERMINISTE : même jeu, mêmes octets
// (horodatage fixe de l'archive, ordre des lignes = ordre du jeu, pas de date du jour). Deux formats :
//  - « format d'import » : les colonnes (libellés exacts) du jeu d'import de l'écran correspondant (`imp-*`) : le classeur se recharge tel quel par « Importation de données » ;
//  - « format propre » (aucun écran d'import) : une colonne par champ de la fiche, les valeurs imbriquées en JSON, et une feuille « Notice » qui dit comment recharger.
// Chaque classeur porte la feuille « Données » puis « Notice ». Le contrôle relit chaque classeur écrit et compare le nombre de lignes au nombre de fiches.
// Sans SIGH_EXPORT_SORTIE, ce fichier ne fait rien (il ne touche jamais au dépôt).
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:sigh_poste/import/classeur_xlsx.dart';

import 'jeu_baguidi/types_piece_historiques.dart';

typedef _Fiche = Map<String, Object?>;

/// Un classeur à écrire.
class ClasseurJeu {
  ClasseurJeu(this.fichier, this.domaine, this.sources, this.entetes, this.lignes, this.format, this.rechargement);
  final String fichier, domaine, sources, format, rechargement;
  final List<String> entetes;
  final List<List<Object?>> lignes;
}

List<_Fiche> _lire(String dossier, String nom) {
  final f = File('$dossier/$nom.json');
  if (!f.existsSync()) return const [];
  return [for (final x in jsonDecode(f.readAsStringSync()) as List) (x as Map).cast<String, Object?>()];
}

Object? _plat(Object? v) {
  if (v == null) return null;
  if (v is num || v is bool) return v;
  if (v is String) return v;
  return jsonEncode(v);
}

/// Format propre : une colonne par champ (ordre de première apparition), valeurs imbriquées en JSON.
ClasseurJeu _propre(String fichier, String domaine, String sources, List<_Fiche> fiches, String rechargement) {
  final cles = <String>[];
  for (final f in fiches) {
    for (final k in f.keys) {
      if (!cles.contains(k)) cles.add(k);
    }
  }
  return ClasseurJeu(fichier, domaine, sources, cles, [for (final f in fiches) [for (final k in cles) _plat(f[k])]], 'propre', rechargement);
}

String _texteTel(Object? v) => v is List ? v.map((x) => '$x').join(' / ') : (v == null ? '' : '$v');

/// Format d'import : les colonnes du jeu [id], remplies par [valeur] (clé de colonne → valeur de la fiche) ; une colonne « liste » dont la valeur est celle d'un choix s'écrit avec le libellé du choix.
ClasseurJeu _import(String fichier, String domaine, String sources, String id, List<_Fiche> fiches, Object? Function(String cle, _Fiche f) valeur) {
  final j = jeuImportParId(id)!;
  final cols = j.colonnesPour(const {});
  final choix = <String, Map<String, String>>{};
  for (final c in cols) {
    if (c.type != 'liste' || c.liste == null) continue;
    try {
      choix[c.cle] = {for (final v in c.liste!(null)) v.valeur: v.label};
    } catch (_) {
      // liste qui dépend du magasin : la valeur brute est écrite (le moteur accepte la valeur comme le libellé).
    }
  }
  Object? v(_Fiche f, ColonneImport c) {
    final x = valeur(c.cle, f);
    if (x == null || (x is String && x.isEmpty)) return null;
    final m = choix[c.cle];
    return m != null && m.containsKey('$x') ? m['$x'] : x;
  }

  final rech = 'Importation de données › « ${j.libelle} » (écran ${j.ecran}) : choisir ce classeur, la feuille « Données » est lue.';
  return ClasseurJeu(fichier, domaine, sources, [for (final c in cols) c.label], [for (final f in fiches) [for (final c in cols) v(f, c)]], 'import ${j.ecran}', rech);
}

/// Les classeurs du jeu [dossierJeu], dans un ordre fixe.
List<ClasseurJeu> classeursDuJeu(String dossierJeu) {
  List<_Fiche> l(String n) => _lire(dossierJeu, n);
  final out = <ClasseurJeu>[];

  // --- Tarifs : un classeur par famille de prestation (format de l'import « Tarifs et prix »), sans prix : le jeu n'en porte aucun. ---
  final tarifs = l('tarifs');
  final familles = {for (final c in enumFamillesTarif.paires) c.$1: c.$2};
  const parFamille = [
    ('tarifs-consultations', 'CONSULTATION', 'Tarifs de consultation'),
    ('tarifs-actes', 'ACTE', 'Prix des actes'),
    ('tarifs-soins-ami', 'AMI', 'Prix des soins (AMI)'),
    ('tarifs-gynecologie-obstetrique', 'GYNECO', 'Prix des actes de gynécologie-obstétrique'),
    ('tarifs-hospitalisation-chambres', 'HOSPITALISATION', 'Prix de l’hospitalisation (journée par type de chambre)'),
    ('tarifs-certificats', 'CERTIFICAT', 'Prix des certificats et attestations'),
    ('tarifs-analyses', 'LABO', 'Prix des analyses de laboratoire'),
    ('tarifs-imagerie', 'IMAGERIE', 'Prix de l’imagerie'),
  ];
  for (final (fichier, fam, domaine) in parFamille) {
    final lignes = [for (final t in tarifs) if (t['famille'] == fam) t];
    out.add(_import(fichier, domaine, 'tarifs (famille $fam)', 'tarifs', lignes, (c, f) {
      switch (c) {
        case 'code':
          return f['code'];
        case 'designation':
          return f['libelle'];
        case 'famille':
          return familles[f['famille']] ?? f['famille'];
        case 'secteur':
          return f['secteur'];
      }
      return null;
    }));
  }
  final connus = {for (final x in parFamille) x.$2};
  final autres = [for (final t in tarifs) if (!connus.contains(t['famille'])) t];
  if (autres.isNotEmpty) {
    out.add(_propre('tarifs-autres-familles', 'Prix des autres familles de prestations', 'tarifs', autres, 'Écran « Tarifs et prix » (cfg-tarifs) : « Nouvelle prestation », fiche par fiche.'));
  }
  out.add(_propre('tarifs-prestations-complet', 'Toutes les prestations tarifées, tous champs (codes de grille, d’acte, d’analyse, alias)', 'tarifs', tarifs,
      'Vue complète sans perte (code de grille, alias, variantes) : pour contrôle. Le rechargement se fait par les classeurs tarifs-* (format d’import).'));
  out.add(_propre('catalogue-tarifaire', 'Catalogue tarifaire (codes de grille, famille, assurabilité)', 'catalogueTarifs', l('catalogueTarifs'),
      'Écran « Catalogue tarifaire » (cfg-catalogue) : pas d’import, à saisir fiche par fiche. Chaque colonne est un champ de la fiche.'));
  out.add(_propre('catalogue-actes', 'Catalogue des actes (projection des prestations)', 'actes', l('actes'),
      'Projection de lecture des prix : elle se reconstruit depuis les prestations de « Tarifs et prix » (importer les classeurs tarifs-*).'));

  // --- Laboratoire ---
  out.add(_import('analyses-catalogue', 'Catalogue des examens de laboratoire', 'examensLabo', 'analyses', l('examensLabo'), (c, f) => switch (c) {
        'code' => f['code'],
        'designation' => f['designation'],
        'section' => f['section'],
        'echantillon' => f['echantillon'],
        'delai' => f['delai'],
        _ => null,
      }));
  out.add(_propre('analyses-variables-resultats', 'Variables de résultat des examens (unités, bornes, décimales)', 'variablesLabo', l('variablesLabo'),
      'Écran « Catalogue des analyses » (variables d’un examen), fiche par fiche, après l’import du catalogue des examens. Colonnes = champs de la fiche.'));
  out.add(_propre('analyses-liste-referentiel', 'Liste de 48 désignations d’analyses (référentiel amorçant l’écran des analyses)', 'analyses (collection) et referentiels.json › analyses', l('analyses'),
      'Liste d’amorçage de l’écran « Catalogue des analyses » : se recharge par l’import des examens (classeur analyses-catalogue).'));

  // --- Imagerie ---
  out.add(_import('imageries-catalogue', 'Catalogue des examens d’imagerie', 'examensImagerie', 'catalogue-imagerie', l('examensImagerie'), (c, f) => switch (c) {
        'code' => f['code'],
        'libelle' => f['label'],
        'modalite' => f['modalite'],
        'voie' => f['voie'],
        _ => null,
      }));
  out.add(_propre('imageries-variables-resultats', 'Variables de compte rendu d’imagerie', 'variablesImagerie', l('variablesImagerie'),
      'Écran « Catalogue d’imagerie » (rubriques et variables d’un examen), fiche par fiche, après l’import du catalogue. Colonnes = champs de la fiche.'));

  // --- Assurances ---
  final souscripteurs = l('souscripteurs');
  final policeDe = {for (final s in souscripteurs) '${s['id']}': s['police']};
  out.add(_import('assureurs', 'Compagnies d’assurance et état des conventions', 'assureurs', 'assureurs', l('assureurs'), (c, f) => switch (c) {
        'code' => f['code'],
        'nom' => f['nom'],
        'tel' => _texteTel(f['tel']),
        'email' => f['email'],
        'convention' => f['convention'],
        _ => null,
      }));
  out.add(_import('souscripteurs', 'Souscripteurs (entreprises assurées)', 'souscripteurs', 'souscripteurs', souscripteurs, (c, f) => switch (c) {
        'nom' => f['nom'],
        'police' => f['police'],
        'assureur' => f['assureur'],
        'categorie' => f['categorie'],
        'effectif' => f['effectif'],
        'dateDebut' => f['dateDebut'],
        'dateFin' => f['dateFin'],
        _ => null,
      }));
  out.add(_import('garanties', 'Garanties (taux et plafonds) par souscripteur', 'garanties', 'garanties', l('garanties'), (c, f) => switch (c) {
        'police' => policeDe['${f['souscripteurId']}'],
        'categorie' => f['categorie'],
        'garantie' => f['libelle'],
        'taux' => f['taux'],
        'source' => f['source'],
        _ => null,
      }));
  // Mesuré par `test/classeurs_rechargement_test.dart` : les garanties des catégories « medecine_travail » et « fiche_aptitude » (12 lignes) ne figurent pas dans la liste des catégories du moteur d'import :
  // l'import les refuse ligne par ligne (« Catégorie »). La date d'effet est vide : à renseigner avant l'import.
  final g = out.removeLast();
  out.add(ClasseurJeu(g.fichier, g.domaine, g.sources, g.entetes, g.lignes, g.format,
      '${g.rechargement} Date d’effet (obligatoire) à renseigner. 12 lignes (catégories « medecine_travail » et « fiche_aptitude ») sont refusées par l’import, ligne par ligne : les retirer du fichier et les saisir à l’écran « Conventions & garanties ».'));
  final ref = (jsonDecode(File('$dossierJeu/referentiels.json').readAsStringSync()) as Map).cast<String, Object?>();
  final bareme = ref['garanties'];
  if (bareme is Map) {
    out.add(_propre('bareme-garanties-referentiel', 'Barème de remboursement (référentiel des garanties : 20 lignes)', 'referentiels.json › garanties', [
      for (final g in (bareme['garanties'] as List)) {...(g as Map).cast<String, Object?>(), 'versionBareme': bareme['version'], 'sourceBareme': bareme['source']}
    ], 'Pas d’import : le barème se recharge garantie par garantie par l’import des garanties (classeur garanties) ou à l’écran « Conventions & garanties ».'));
  }

  // --- Stock et pharmacie ---
  final fournisseurs = l('fournisseurs');
  out.add(_import('catalogue-produits', 'Catalogue des produits (prix d’achat et de vente)', 'produits', 'produits', l('produits'), (c, f) => switch (c) {
        'code' => f['code'],
        'designation' => f['designation'],
        'categorie' => f['categorie'],
        'unite' => f['unite'],
        'prixAchat' => f['prixAchat'],
        'prixVente' => f['prixVente'],
        'seuil' => f['seuilAlerte'],
        'emplacement' => f['emplacement'],
        'fournisseur' => f['fournisseur'],
        _ => null,
      }));
  out.add(_import('fournisseurs', 'Fournisseurs', 'fournisseurs', 'fournisseurs', fournisseurs, (c, f) => switch (c) {
        'code' => f['code'],
        'nom' => f['nom'],
        'type' => f['type'],
        'ville' => f['ville'],
        'adresse' => f['adresse'],
        'tel' => f['tel'],
        'ifu' => f['ifu'],
        'delai' => f['delai'],
        'banque' => f['banque'],
        'compte' => f['compte'],
        _ => null,
      }));
  out.add(_import('emplacements-stock', 'Emplacements de rangement du stock', 'emplacements', 'emplacements', l('emplacements'), (c, f) => switch (c) {
        'code' => f['code'],
        'libelle' => f['libelle'],
        'zone' => f['zone'],
        'temperature' => f['temperature'],
        _ => null,
      }));

  // --- Types de pièces certifiantes (Direction, 25/11/2026) : exportés AVEC leurs textes, puis vidés du jeu livré. La source est la liste d'avant le 25/11/2026 (outil), le jeu n'en portant plus ;
  // les textes en vigueur sont les versions en base (`modelesCertificat` du jeu : aucune) ; une trame garde son gabarit. Le classeur se recharge À L'IDENTIQUE (test `types_piece_classeur_test.dart`).
  out.add(classeurTypesPiece(typesPieceHistoriques(), l('modelesCertificat')));

  // --- Logistique, RH, pilotage ---
  // Parc technique (24/11/2026) : la collection `materiel` du jeu est vide, le parc que l'écran proposait venait d'une semence du domaine (`admAmorcerMateriel`, 18 équipements déduits des documents,
  // marque, n° de série et mise en service NON relevés) : c'est cette semence qui est exportée (date fixe : export déterministe) ; l'écran ne la sème plus dans un build sans jeu.
  out.add(_propre('parc-technique', 'Parc technique et maintenance (équipements proposés, à compléter)', 'materiel (semence admAmorcerMateriel)', [for (final f in admAmorcerMateriel(DateTime(2026, 11, 24))) f],
      'Écran « Parc technique & maintenance » (m13-maintenance) : pas d’import, à saisir fiche par fiche (« Ajouter » : équipement, catégorie, localisation, état, périodicité). Marque, n° de série et mise en service ne sont pas relevés.'));
  out.add(_propre('ambulances', 'Répertoire des ambulances et structures partenaires', 'ambulances', l('ambulances'),
      'Écran « Répertoire des ambulances » (m13-repertoire-ambulances) : pas d’import, à saisir fiche par fiche. Les numéros du jeu sont fictifs (non composables).'));
  out.add(_propre('primes-grille', 'Grille des primes (montants par fonction) et historique', 'grillePrimes, historiquePrimes', [...l('grillePrimes'), ...l('historiquePrimes')],
      'SAUVEGARDE : la grille est GARDÉE par le build sans jeu (Direction, 24/11/2026). Écran « Primes » (m10-primes) : « Modifier cette prime » (version datée), « Nouvelle prime », « Retirer » avec motif. Pas d’import.'));
  out.add(_propre('bareme-sanctions-ns131', 'Barème des points de sanction (note de service 131) et historique', 'baremeNS131, historiqueBareme', [...l('baremeNS131'), ...l('historiqueBareme')],
      'SAUVEGARDE : le barème est GARDÉ par le build sans jeu (Direction, 24/11/2026). Il se modifie à l’écran des évaluations NS 131 (m10-evaluations : critères, version datée, motif). Pas d’import.'));
  out.add(_propre('objectifs-pilotage', 'Objectifs chiffrés du pilotage (cibles et seuils d’alerte, à valider)', 'objectifsPilotage', l('objectifsPilotage'),
      'SAUVEGARDE : les objectifs sont GARDÉS par le build sans jeu (Direction, 24/11/2026). Les cibles et seuils se modifient à l’écran des objectifs de pilotage (arrêt par un rôle habilité, motif si le chiffre change). Pas d’import.'));
  return out;
}

/// Le classeur des types de pièces certifiantes (format de l'import « types-piece ») : une ligne par type, valeurs de [lignesImportTypePiece] (une seule définition, relue par l'import), le texte
/// en vigueur au jour de l'export tiré des [versions] (`modelesCertificat`).
ClasseurJeu classeurTypesPiece(List<_Fiche> types, List<_Fiche> versions, {String jour = '2026-11-25'}) {
  String? texte(_Fiche t) => patModeleEnVigueur(patCleModele('${t['id']}', patTrameDuType('${t['id']}', t)), versions, jour)?['corps'] as String?;
  final lignes = {for (final t in types) '${t['id']}': lignesImportTypePiece(t, texte: texte(t))};
  return _import('types-pieces-certifiantes', 'Types de pièces certifiantes et leurs textes en vigueur', 'typesPiece, modelesCertificat (jeu livré jusqu’au 25/11/2026, puis vidé)', 'types-piece',
      types, (c, f) => lignes['${f['id']}']![c]);
}

/// Les octets d'un classeur : « Données » puis « Notice ».
List<int> octetsClasseur(ClasseurJeu c) {
  final notice = <List<Object?>>[
    ['Classeur', c.fichier],
    ['Domaine', c.domaine],
    ['Collections du jeu', c.sources],
    ['Format', c.format.startsWith('import') ? 'Format d’IMPORT (${c.format.substring(7)}) : en-têtes exacts du modèle d’importation de l’écran' : 'Format propre (aucun écran d’import) : une colonne par champ de la fiche, valeurs imbriquées en JSON'],
    ['Lignes', c.lignes.length],
    ['Pour recharger', c.rechargement],
    ['Données', 'Fictives ou pseudonymisées (jeu de démonstration du dépôt). À contrôler et compléter par la clinique avant tout usage ; aucun prix n’est inventé par le logiciel : une cellule vide reste « à valider ».'],
    ['Date', 'Export du 24/11/2026 (outil apps/poste/tool/exporter_jeu_xlsx.dart, déterministe)'],
  ];
  return ecrireClasseur([
    FeuilleXlsx('Données', [c.entetes, ...c.lignes], largeurs: [for (final e in c.entetes) e.length + 4 < 14 ? 14.0 : e.length + 4.0]),
    FeuilleXlsx('Notice', notice, entete: false, largeurs: const [22, 120]),
  ]);
}

/// `LISEZ-MOI.md` : ce que contient le dossier, ce que la livraison sans jeu vide, ce qu'elle garde.
String lisezMoi(List<ClasseurJeu> classeurs) {
  final b = StringBuffer()
    ..writeln('# Données livrées en classeurs xlsx')
    ..writeln()
    ..writeln('Export du 24/11/2026 des données chiffrées du jeu de la clinique (fictives ou pseudonymisées). Le **build sans jeu** (installateur de production) NE LES CONTIENT PLUS : ')
    ..writeln('on les recharge ici, par l\'écran d\'import quand il existe, ou à l\'écran de saisie.')
    ..writeln()
    ..writeln('Régénération déterministe (mêmes données, mêmes octets), depuis `apps/poste` :')
    ..writeln()
    ..writeln('```')
    ..writeln('TZ=UTC SIGH_EXPORT_SORTIE=../../docs/donnees-livrees flutter test tool/exporter_jeu_xlsx.dart')
    ..writeln('```')
    ..writeln()
    ..writeln('Chaque classeur a une feuille « Données » (en-têtes en ligne 1) et une feuille « Notice » (comment recharger). Les classeurs « import » ont les en-têtes exacts du modèle de')
    ..writeln('l\'écran (« Importation de données »). Les prix ne sont pas dans le jeu : les colonnes de prix des classeurs `tarifs-*` sont vides et se remplissent avant l\'import')
    ..writeln('(prix non assuré, prix assuré, date d\'effet : obligatoires à l\'import).')
    ..writeln()
    ..writeln('| Classeur | Domaine | Lignes | Format | Pour recharger |')
    ..writeln('|---|---|---:|---|---|');
  var total = 0;
  for (final c in classeurs) {
    total += c.lignes.length;
    b.writeln('| `${c.fichier}.xlsx` | ${c.domaine} | ${c.lignes.length} | ${c.format} | ${c.rechargement.replaceAll('|', '/')} |');
  }
  b
    ..writeln()
    ..writeln('Total : ${classeurs.length} classeurs, $total lignes.')
    ..writeln()
    ..writeln('## Ce que le build sans jeu VIDE (`cfbCollectionsLivreesVides`)')
    ..writeln()
    ..writeln('`${cfbCollectionsLivreesVides.join('`, `')}` ; et, dans `referentiels.json`, `${cfbReferentielsLivresVides.join('`, `')}`.')
    ..writeln()
    ..writeln('## Ce qu\'il GARDE (configuration structurelle sans valeur chiffrée de clinique)')
    ..writeln()
    ..writeln('Rôles et droits (`rbac`, `rolesBase`), modules (`modulesManifeste`, `modulesActifs`), plan comptable SYSCOHADA (`comptes`), taxes et paramètres fiscaux officiels (`paramFiscal`, `baremeAib`, `situationsAib`, `parametresAib`, `obligationsFiscales`), ')
    ..writeln('modèles de documents (`modelesBadge`, `modelesMessage`, `modelesCertificat`, `fichesDocumentaires`), natures de facture, types et modalités de versement, ')
    ..writeln('coupures, banques et caisse, centres de coûts, secteurs, spécialités, postes de l\'organigramme, régimes de travail, unités de laboratoire, pathologies, axes et états du plan d\'action (`pta*`), ')
    ..writeln('enquêtes, identité légale, types de chambre (libellés sans prix), et, GARDÉS sur décision de la Direction du 24/11/2026 (modifiables à leur écran), la grille des primes (`grillePrimes`), le barème des sanctions NS 131 (`baremeNS131`) et les objectifs de pilotage (`objectifsPilotage`) : leurs classeurs servent de sauvegarde. ')
    ..writeln()
    ..writeln('Le détail, les raisons et la mesure du build sans jeu : `docs/modifications/export-xlsx-et-vidage-tarifs-24-11.md` et `docs/modifications/jeux-gardes-vides-rechargement-24-11.md`.');
  return b.toString();
}

void main() {
  final sortie = Platform.environment['SIGH_EXPORT_SORTIE'];
  test('exporte les données chiffrées du jeu en classeurs xlsx', () {
    final classeurs = classeursDuJeu('assets/donnees/jeu');
    final dossier = Directory(sortie!);
    dossier.createSync(recursive: true);
    for (final f in dossier.listSync().whereType<File>()) {
      if (f.path.endsWith('.xlsx') || f.path.endsWith('LISEZ-MOI.md')) f.deleteSync();
    }
    for (final c in classeurs) {
      final octets = octetsClasseur(c);
      File('${dossier.path}/${c.fichier}.xlsx').writeAsBytesSync(octets);
      // Relecture : le nombre de lignes de la feuille « Données » (hors en-tête) est celui des fiches.
      final relu = lireClasseur(octets).first;
      expect(relu.lignes.length - 1, c.lignes.length, reason: c.fichier);
    }
    File('${dossier.path}/LISEZ-MOI.md').writeAsStringSync(lisezMoi(classeurs).replaceAll('\n', '\r\n'));
    // ignore: avoid_print
    print('Export : ${classeurs.length} classeurs dans ${dossier.path}');
  }, skip: sortie == null || sortie.isEmpty ? 'SIGH_EXPORT_SORTIE non défini : rien à exporter' : false);
}
