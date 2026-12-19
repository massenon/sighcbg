part of 'jeux_import.dart';

/// M10, LOT 2 du module RH (Direction, 24/11/2026) : le CLASSEUR D'IMPORT DE LA GRILLE SALARIALE.
///
/// Une ligne = un échelon d'une catégorie et son COEFFICIENT RELATIF (aucun montant : le salaire est coefficient × valeur de référence, saisie à l'écran de la grille, jamais dans un
/// fichier). Toutes les lignes d'un fichier portent la MÊME date d'effet : le lot écrit UNE version de grille datée (`grillesSalariales`), jamais un écrasement ; la valeur de référence et
/// la règle de passage d'échelon de la version en vigueur sont REPRISES (la valeur n'est jamais inventée : vide si aucune version ne la porte).
///
/// Jeu RESTREINT (rémunération : RG-13) : ses lignes ne voyagent jamais dans une demande à la mère. POINT DE JONCTION : ce jeu n'est PAS encore dans [jeuxImport] ; l'écran
/// `imp-grille-salariale`, son entrée au manifeste et ses droits sont l'objet du lot « écrans » (les cliquets de parité exigent qu'un jeu listé ait son écran). Il se rejoue
/// aujourd'hui directement par `analyserLignes` / `appliquer`.

const String collectionGrillesSalariales = 'grillesSalariales';

final JeuImport jeuGrilleSalariale = JeuImport(
  id: 'grille-salariale',
  octetsMaxDefaut: octetsMaxImportCourt,
  ecran: 'imp-grille-salariale',
  libelle: 'Importation de la grille salariale',
  module: 'M10',
  statut: 'supporte',
  description: 'Catégories, échelons et coefficients relatifs de la grille salariale, avec une date d’effet : une NOUVELLE VERSION datée, jamais un écrasement.',
  source: 'Écran « Grille salariale » (paramètres RH) : la structure se règle ou se remplace par ce classeur ; la valeur de référence se saisit à l’écran.',
  limite:
      'Aucun montant dans le fichier : le salaire d’une catégorie et d’un échelon est le coefficient multiplié par la valeur de référence que la clinique saisit. Toutes les lignes portent la même date d’effet. Les échelons d’une catégorie se numérotent de 1 sans trou et leurs coefficients ne baissent pas.',
  cibles: const [collectionGrillesSalariales],
  fichierModele: 'modele-import-grille-salariale',
  restreint: true,
  gesteExiste: 'Une catégorie tenue se règle par une nouvelle version : donnez-lui une date d’effet, la version en vigueur n’est jamais réécrite.',
  colonnes: [
    _oblig('categorie', 'Catégorie (code)', 'texte', motif: RegExp(r'^[A-Za-z0-9_-]{1,12}$'), motifTexte: '1 à 12 lettres, chiffres, tiret ou souligné', exemple: 'C1'),
    _col('libelleCategorie', 'Intitulé de la catégorie', 'texte', longueurMax: 120, exemple: 'Personnel d’appui'),
    _oblig('echelon', 'Échelon', 'entier', min: 1, max: 30, exemple: 1),
    _oblig('coefficient', 'Coefficient relatif', 'decimal', min: 0.01, exemple: 100, aide: 'Sans unité : le salaire est ce coefficient multiplié par la valeur de référence.'),
    _oblig('dateEffet', 'Date d’effet', 'date', exemple: '2027-01-01'),
    _col('dureeEchelonMois', 'Durée de passage d’échelon (mois)', 'entier', min: 0, max: 240, exemple: 24, aide: 'Vide : on garde la règle de la version en vigueur.'),
    _col('source', 'Source', 'texte', longueurMax: 160, exemple: ''),
  ],
  contexte: (port) => {'versions': port.actives(collectionGrillesSalariales)},
  cle: (v) => ['${_n(v['categorie'])}|${v['echelon']}'],
  existe: (v, ctx) => null,
  regles: _aucun,
  reglesLot: (lignes, ctx) {
    final out = <ProblemeImport>[];
    final valides = [for (final l in lignes) if (l.etat != 'refus') l];
    if (valides.isEmpty) return out;
    final dates = {for (final l in valides) '${l.v['dateEffet']}'};
    if (dates.length > 1) {
      out.add(constat('Date d’effet', dates.join(', '), 'DATES_DIFFERENTES', importRefus, 'les lignes portent plusieurs dates d’effet : un fichier écrit UNE version de grille',
          'Gardez une seule date d’effet par fichier ; la version suivante s’importe dans un second fichier.'));
    } else {
      final d = dates.first;
      final doublon = (ctx['versions'] as List).cast<Map>().any((x) => '${x['dateEffet'] ?? ''}'.startsWith(d));
      if (doublon) {
        out.add(constat('Date d’effet', d, 'VERSION_DEJA_TENUE', importRefus, 'une version de la grille porte déjà cette date d’effet',
            'Choisissez une date d’effet postérieure : une version tenue ne se réécrit jamais.'));
      }
    }
    final parCat = <String, List<LigneImport>>{};
    for (final l in valides) {
      parCat.putIfAbsent('${l.v['categorie']}', () => []).add(l);
    }
    for (final e in parCat.entries) {
      final tri = [...e.value]..sort((a, b) => (a.v['echelon'] as num).compareTo(b.v['echelon'] as num));
      for (var i = 0; i < tri.length; i++) {
        if ((tri[i].v['echelon'] as num) != i + 1) {
          out.add(constat('Échelon', tri[i].v['echelon'], 'ECHELONS_NON_CONSECUTIFS', importRefus, 'les échelons de la catégorie ${e.key} ne sont pas numérotés de 1 sans trou',
              'Numérotez les échelons 1, 2, 3 dans l’ordre.').avecLigne(tri[i].n));
          break;
        }
        if (i > 0 && (tri[i].v['coefficient'] as num) < (tri[i - 1].v['coefficient'] as num)) {
          out.add(constat('Coefficient relatif', tri[i].v['coefficient'], 'COEFFICIENT_DECROISSANT', importRefus, 'le coefficient baisse d’un échelon à l’autre dans la catégorie ${e.key}',
              'Les coefficients d’une catégorie ne baissent pas.').avecLigne(tri[i].n));
          break;
        }
      }
    }
    return out;
  },
  ecrire: (lignes, ecrireFiche, lot, ctx, port) {
    if (lignes.isEmpty) return;
    final dateEffet = '${lignes.first.v['dateEffet']}';
    final precedentes = [for (final x in (ctx['versions'] as List).cast<Map<String, Object?>>()) if ('${x['dateEffet'] ?? ''}'.compareTo(dateEffet) <= 0) x]
      ..sort((a, b) => '${a['dateEffet'] ?? ''}'.compareTo('${b['dateEffet'] ?? ''}'));
    final base = precedentes.isEmpty ? null : precedentes.last;
    final cats = <String, Map<String, Object?>>{};
    for (final l in lignes) {
      final v = l.v;
      final c = cats.putIfAbsent('${v['categorie']}', () => {'code': '${v['categorie']}', 'libelle': v['libelleCategorie'] ?? '${v['categorie']}', 'echelons': <Map<String, Object?>>[]});
      (c['echelons'] as List<Map<String, Object?>>).add({'rang': v['echelon'], 'coefficient': v['coefficient']});
    }
    final duree = lignes.map((l) => l.v['dureeEchelonMois']).where((x) => x != null).firstOrNull ?? base?['dureeEchelonMois'];
    ecrireFiche(collectionGrillesSalariales, {
      'dateEffet': dateEffet,
      'valeurReference': base?['valeurReference'],
      'uniteReference': base?['uniteReference'] ?? 'point',
      'dureeEchelonMois': duree,
      'categories': cats.values.toList(),
      'aValider': true,
      if (lignes.first.v['source'] != null) 'source': lignes.first.v['source'],
    });
  },
  dependances: (lot, port) => null,
);
