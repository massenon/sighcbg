part of 'jeux_import.dart';

/// LES NOMENCLATURES NORMÉES (Configuration v2, 07/12/2026) : la CIM-10, la classification BI-RADS et les tranches d'âge du ministère s'IMPORTENT du fichier de
/// l'utilisateur (CSV ou Excel), par le moteur commun (modèle, vérification ligne par ligne, lot annulable). Le logiciel ne livre AUCUNE de ces nomenclatures :
///  * CIM-10 : le référentiel des pathologies (`pathologies`) ; chaque code importé naît « à valider » (le Directeur Médical l'arrête), comme à l'écran ;
///  * BI-RADS : les catégories par modalité (`categoriesBirads`) ; seule la graine ACR 0 à 6 existe à côté (`img_birads.dart`), « à valider par le radiologue » ;
///  * tranches d'âge : une NOUVELLE VERSION DATÉE du réglage `consultation.tranchesAgeMorbidite` (une ligne par tranche, âge de début), jamais une tranche inventée.
/// Les écrans de ces jeux sont ajoutés par le poste (`imp-pathologies`, `imp-birads`, `imp-tranches-age`, absents du manifeste engendré) et reçoivent les droits
/// de leur écran métier (`m2-pathologies`, `cfg-imagerie-catalogue`).

const String _colPathologies = 'pathologies';

/// Les écrans des trois jeux (ajoutés par le poste, `DonneesNavigation.ecransAjoutes`).
const String ecranImportPathologies = 'imp-pathologies';
const String ecranImportBirads = 'imp-birads';
const String ecranImportTranchesAge = 'imp-tranches-age';

/// Le motif de la version du réglage écrite par l'import des tranches d'âge.
const String motifTranchesImportees = 'Tranches d’âge importées (fichier du ministère)';

/// Le texte du réglage des tranches (« 1; 5; 15; 50 ») à partir des âges de début lus du fichier : 0 (la première tranche) est implicite et retiré, les âges sont triés.
String csTexteTranchesAge(Iterable<int> debuts) {
  final l = {for (final d in debuts) if (d > 0) d}.toList()..sort();
  return l.join('; ');
}

String _chapitrePathologie(Object? v) {
  final t = _n(v).trim();
  if (t.isEmpty) return 'autres';
  final c = csChapitresPathologie.where((x) => _n(x['id']) == t || _n(x['label']) == t).firstOrNull;
  return c == null ? 'autres' : '${c['id']}';
}

// --- CIM-10 -------------------------------------------------------------------------------------------------------------------------

final JeuImport jeuPathologiesCim10 = JeuImport(
  id: 'pathologies-cim10',
  octetsMaxDefaut: octetsMaxImportCourt,
  ecran: ecranImportPathologies,
  libelle: 'Importation du référentiel des pathologies (CIM-10)',
  module: 'M2',
  statut: 'supporte',
  description: 'Référentiel de morbidité : code CIM-10 (ou de la nomenclature de la clinique), libellé, chapitre, déclaration obligatoire.',
  source: 'Fichier CIM-10 fourni par la clinique ou le ministère : le logiciel n’en livre aucun.',
  limite: 'Chaque pathologie importée naît « à valider » : le Directeur Médical l’arrête à l’écran « Pathologies & morbidité ». Un chapitre inconnu est rangé « autres ».',
  cibles: const [_colPathologies],
  fichierModele: 'modele-import-pathologies-cim10',
  gesteExiste: 'Retirez la ligne : une pathologie tenue se modifie à l’écran « Pathologies & morbidité ».',
  colonnes: [
    _oblig('code', 'Code CIM-10', 'texte', longueurMax: 20, exemple: 'A00', aide: 'Le code de la nomenclature, tel que le fichier source l’écrit.'),
    _oblig('libelle', 'Libellé', 'texte', longueurMax: 200, exemple: 'Choléra'),
    _col('chapitre', 'Chapitre', 'texte', longueurMax: 80, exemple: '', aide: 'Identifiant ou libellé d’un chapitre de l’écran ; vide ou inconnu : « autres ».'),
    _col('notifiable', 'Déclaration obligatoire', 'liste', liste: _ouiNon, exemple: '', aide: 'Oui : la pathologie est signalée comme à déclaration obligatoire. Vide : Non.'),
  ],
  contexte: (port) => {'codes': _actifsParCode(port, _colPathologies, 'code')},
  cle: (v) => [_n(v['code'])],
  existe: (v, ctx) {
    final x = (ctx['codes'] as Map)[_n(v['code'])] as _V?;
    return x != null ? 'le code « ${x['code']} » est déjà au référentiel (${x['libelle']})' : null;
  },
  regles: (v, ctx, sc, n) => [
    _avert('Code CIM-10', '', 'A_VALIDER', 'pathologie importée « à valider » : elle compte à la morbidité, mais attend l’arrêt du Directeur Médical',
        'Le Directeur Médical (ou un médecin) l’arrête à l’écran « Pathologies & morbidité ».'),
  ],
  ecrire: (lignes, ecrireFiche, lot, ctx, port) {
    for (final l in lignes) {
      final v = l.v;
      ecrireFiche(_colPathologies, {
        'code': '${v['code']}'.trim(),
        'libelle': '${v['libelle']}'.trim(),
        'chapitre': _chapitrePathologie(v['chapitre']),
        'notifiable': v['notifiable'] == 'oui',
        'aValider': true,
        'source': 'Importée le ${DateTime.tryParse(port.jour) == null ? port.jour : dateFR(DateTime.parse(port.jour))} — à arrêter par le Directeur Médical',
      });
    }
  },
  dependances: (lot, port) {
    final codes = {for (final id in _ecritsDe(lot, _colPathologies)) '${port.parId(_colPathologies, id)?['code'] ?? ''}'};
    final c = port.toutes('consultations').where((x) => (x['pathologies'] as List? ?? const []).any((p) => codes.contains('$p'))).firstOrNull;
    return c == null
        ? null
        : DependanceImport('PATHOLOGIE_UTILISEE', 'une consultation retient déjà une pathologie de ce lot', 'Archivez la pathologie à l’écran « Pathologies & morbidité » plutôt que d’annuler son lot.');
  },
);

// --- BI-RADS ------------------------------------------------------------------------------------------------------------------------

String _cleBirads(Object? modalite, Object? categorie) => '${_n(modalite)}|${_n(categorie).toUpperCase()}';

final JeuImport jeuBirads = JeuImport(
  id: 'birads',
  octetsMaxDefaut: octetsMaxImportCourt,
  ecran: ecranImportBirads,
  libelle: 'Importation des catégories BI-RADS',
  module: 'CFG',
  statut: 'supporte',
  description: 'Classification BI-RADS des comptes rendus de mammographie et d’échographie mammaire : catégorie, libellé, conduite à tenir.',
  source: 'Fichier fourni par le radiologue (classification ACR en vigueur, sous-catégories et conduites de la clinique).',
  limite: 'Sans import, le compte rendu propose la graine ACR 0 à 6, marquée « à valider par le radiologue » ; une catégorie importée remplace la graine pour sa modalité.',
  cibles: const [colCategoriesBirads],
  fichierModele: 'modele-import-birads',
  gesteExiste: 'Retirez la ligne : une catégorie tenue se modifie à l’écran « Catalogue de l’imagerie ».',
  colonnes: [
    _oblig('modalite', 'Modalité', 'liste', liste: (_) => [for (final e in biradsModalites.entries) ValeurListe(e.key, e.value)], exemple: 'Mammographie'),
    _oblig('categorie', 'Catégorie', 'texte',
        motif: RegExp(r'^[0-6][A-Ca-c]?$'), motifTexte: 'un chiffre de 0 à 6, suivi au plus d’une lettre A, B ou C', exemple: '4A', aide: 'Catégorie ACR, ou sous-catégorie (4A, 4B, 4C).'),
    _oblig('libelle', 'Libellé', 'texte', longueurMax: 160, exemple: 'Faible suspicion de malignité'),
    _col('conduite', 'Conduite à tenir', 'texte', longueurMax: 400, exemple: '', aide: 'Recommandation du radiologue, reprise sous la catégorie au compte rendu.'),
    // La case de la fiche « À valider par le radiologue » (08/12/2026) : facultative, un fichier d'avant s'importe encore sans elle (catégorie validée).
    _col('aValider', 'À valider par le radiologue', 'liste', liste: _fixe(['Oui', 'Non']), aide: 'Oui : la catégorie porte la mention « à valider » jusqu’à la relecture du radiologue. Vide : Non.'),
  ],
  contexte: (port) => {
    'tenues': {for (final x in port.actives(colCategoriesBirads)) _cleBirads(x['modalite'], x['categorie']): x},
  },
  cle: (v) => [_cleBirads(v['modalite'], v['categorie'])],
  existe: (v, ctx) {
    final x = (ctx['tenues'] as Map)[_cleBirads(v['modalite'], v['categorie'])] as _V?;
    return x != null ? 'la catégorie BI-RADS ${x['categorie']} (${biradsModalites[x['modalite']] ?? x['modalite']}) existe déjà' : null;
  },
  regles: _aucun,
  ecrire: (lignes, ecrireFiche, lot, ctx, port) {
    for (final l in lignes) {
      final v = l.v;
      ecrireFiche(colCategoriesBirads, {
        'modalite': v['modalite'],
        'categorie': '${v['categorie']}'.trim().toUpperCase(),
        'libelle': '${v['libelle']}'.trim(),
        if ('${v['conduite'] ?? ''}'.trim().isNotEmpty) 'conduite': '${v['conduite']}'.trim(),
        if (v['aValider'] == 'Oui') 'aValider': true,
      });
    }
  },
  dependances: (lot, port) => null,
);

// --- TRANCHES D'ÂGE DU MINISTÈRE -----------------------------------------------------------------------------------------------------

final JeuImport jeuTranchesAge = JeuImport(
  id: 'tranches-age',
  octetsMaxDefaut: octetsMaxImportCourt,
  ecran: ecranImportTranchesAge,
  libelle: 'Importation des tranches d’âge du ministère',
  module: 'M2',
  statut: 'supporte',
  description: 'Tranches d’âge du rapport sanitaire : une ligne par tranche, l’âge (en années) où elle commence.',
  source: 'Canevas du rapport mensuel fourni par le ministère de la Santé : aucune tranche n’est livrée par le logiciel.',
  limite: 'Le fichier entier devient UNE nouvelle version datée du jour du réglage « Morbidité : âges de début des tranches » ; la version précédente reste pour les mois passés.',
  cibles: const [parCollectionParametres],
  fichierModele: 'modele-import-tranches-age',
  colonnes: [
    _oblig('debut', 'Âge de début (ans)', 'entier', min: 0, max: 150, exemple: 0, aide: 'La première tranche commence à 0 ; chaque ligne suivante donne l’âge où commence la tranche suivante.'),
    _col('libelle', 'Libellé (facultatif)', 'texte', longueurMax: 60, exemple: '', aide: 'Repris à titre d’information : l’écran recompose les libellés « 1-4 ans ».'),
  ],
  contexte: (port) => {'jour': port.jour},
  cle: (v) => ['${v['debut']}'],
  existe: (v, ctx) => null,
  regles: _aucun,
  reglesLot: (lignes, ctx) {
    final debuts = [for (final l in lignes) if (l.v['debut'] is num) (l.v['debut'] as num).toInt()];
    if (debuts.where((d) => d > 0).isEmpty) {
      return [
        _refus('Âge de début (ans)', '', 'TRANCHES_INSUFFISANTES', 'le fichier ne découpe aucune tranche : il faut au moins un âge de début supérieur à 0',
            'Ajoutez une ligne par tranche du canevas du ministère (0, puis l’âge de début de chaque tranche suivante).')
      ];
    }
    return const [];
  },
  ecrire: (lignes, ecrireFiche, lot, ctx, port) {
    const cle = 'consultation.tranchesAgeMorbidite';
    final def = definitionDeParametre(cle);
    final versions = [for (final x in port.toutes(parCollectionParametres)) if (x['cle'] == cle && x['statut'] != 'archive') Parametre.fromJson(x)];
    final texte = csTexteTranchesAge([for (final l in lignes) if (l.v['debut'] is num) (l.v['debut'] as num).toInt()]);
    final r = Parametres.proposer(
        definition: def, versions: versions, usages: const [], valeur: texte, dateEffet: port.jour, auteur: port.utilisateur, creeLe: port.jour, motif: motifTranchesImportees);
    if (!r.ok) throw StateError('${r.refus!.code} : ${r.refus!.motif}');
    ecrireFiche(parCollectionParametres, {...r.valeur!.toJson(), 'id': r.valeur!.id});
  },
  dependances: (lot, port) => null,
);
