/// TOUT SYNCHRONISER (décision de l'utilisateur du 10/12/2026). Un relevé a trouvé des collections écrites par le poste et déclarées NULLE PART : ni dans le pont du poste
/// (`collectionsActivite`), ni dans la table des familles de la mère (`familles`). Elles ne voyageaient pas entre postes. Cette liste est la SEULE source de leur régime :
/// le pont du poste, la mère (famille et exclusion des téléphones) et la configuration diffusée la lisent ; aucune n'est recopiée ailleurs.
///
/// Le régime de chacune (tableau complet : `docs/specs/SYNC-TOUTES-COLLECTIONS.md`) :
///  * [syncV3Fiches] — famille A : fiche descriptive, fusion CHAMP À CHAMP à trois voies au poste (ce que l'agent a changé ici est gardé, le reste suit le journal), la mère
///    garde la première valeur reçue d'un champ modifié de deux côtés et CONSIGNE le conflit (`conflits`, nommé à la console). C'est aussi le régime des comptes rendus et des
///    registres : ils se créent en brouillon puis se complètent ou se valident sur la MÊME fiche ; en ajout seul (B), la mère refuserait cette validation.
///  * [syncV3AjoutSeul] — famille B : une ligne écrite ne se modifie jamais (la seconde création est refusée `fiche_existe`, une modification `journal_immuable`).
///  * [syncV3ConfigurationMere] — famille R : la mère seule écrit, elle publie avec la configuration ; un fileul reçoit et ne réécrit pas (« réglé sur la mère »).
///  * [registresNumerotes] — famille A, plus la NUMÉROTATION DES REGISTRES : un poste rattaché écrit un numéro PROVISOIRE, la mère attribue le rang DÉFINITIF à la création.
///  * [syncV3LocalesAuPoste] — restent PROPRES au poste, avec leur motif.
///
/// Aucune ne part vers un téléphone ([syncV3JamaisMobile]) : la plupart sont nominatives, médicales (PTME, maternité, transfusion), financières ou du personnel (paie) ; aucun
/// écran du mobile ne les lit. Elles voyagent CHIFFRÉES vers le relais comme le reste, et restent filtrées par les droits à l'affichage.
library;

import '../maternite/mat_specification.dart' show matFormatNumeroNaissanceGraine;
import '../numerotation/numerotation.dart' show Numerotation, numeroFormate;
import '../numerotation/plages.dart' show PlageNumeros;

/// Famille A (fiches descriptives, fusion champ à champ, conflit consigné). Les registres numérotés ([registresNumerotes]) sont ici aussi.
const syncV3Fiches = <String>[
  // Maternité
  'grossesses', 'accouchements', 'naissances', 'partogrammes', 'dossiersObstetricaux', 'planificationFamiliale', 'registreSONU', 'ptme', 'soinsCuratifsMaternite',
  'suiviMaternite', 'crMaternite', 'deces', 'vaccinationsNouveauNe', 'vaccinations', 'suitesCouches', 'avortements', 'soinsApresAvortement', 'demandesImagerieMaternite',
  // Soins et urgences
  'bilansHydriques', 'evaluationsInfirmieres', 'transmissionsInfirmieres', 'transfertsServices', 'passagesUrgences', 'trisArrivee', 'declarationsMdo', 'suivisChroniques',
  'evenementsIndesirables', 'consignesReleve', 'scoresGlasgow', 'rapportsMedicaux', 'visitesHospi', 'sortiesAvisMedical', 'lits',
  // Dossier patient (références et contre-références, pièces du dossier, conventions de médecine du travail)
  'fichesReference', 'contreReferences', 'pieces', 'conventionsVisites',
  // Laboratoire, imagerie, banque de sang
  'controlesQualiteLabo', 'bordereauxSousTraitance', 'resultatsImagerie', 'clichesImagerie', 'poches', 'donneurs', 'surveillancesTransfusion', 'seuilsDelta',
  // Pharmacie, stock et achats (le STOCK ne voyage jamais comme un champ : par ses variations, `deltasCompteurs`, et la réserve de chaque poste — RG-03)
  'kitsUrgence', 'rappelsLots', 'retoursFournisseurs', 'dispensations', 'transferts', 'inventaires', 'comptagesInventaire', 'livraisons', 'pvReceptions',
  'facturesFournisseurs', 'depenses',
  // Caisse : bons de décaissement (circuit émetteur, DAF, DG, caissier ; 11/12/2026). Les écritures du décaissement voyagent dans `ecritures`.
  'bonsDecaissement',
  // Comptabilité (les ÉCRITURES qu'elles engendrent voyagent dans `ecritures`, équilibrées à la pièce — RG-10)
  'cloturesMensuelles', 'exportsComptables', 'justificationsMecef', 'rapprochements', 'clotures', 'archivesExercice', 'echeancesFiscales',
  // Bloc
  'cpa', 'crOperatoires', 'crAnesthesie', 'checklistsBloc', 'modelesIntervention',
  // Dotations, dons et prises en charge sociales
  'campagnesGratuites', 'donateurs', 'enveloppesDotation', 'prisesEnChargeSociales',
  // Personnel et paie
  'bulletins', 'avances', 'heuresSup', 'pretsEtudes', 'assurancesPersonnel', 'joursFeries',
  // Hygiène : bordereaux de déchets biomédicaux (pesées, stockage, filière ; 11/12/2026)
  'bordereauxDasri',
  // Les RANGS NON UTILISÉS des plages de secours des registres (10/12/2026) : inscrits par la mère, lus par tous les postes (trous justifiés du registre).
  'rangsNonUtilises',
  // Administration (registres M13 : ambulance, événements, bibliothèque documentaire)
  'ambulance', 'evenementsEtablissement', 'documents',
];

/// Famille B (ajout seul). LE JOURNAL FISCAL (Direction, 06/12/2026) : la trace INALTÉRABLE des événements de la certification MECeF, garde du poste « une ligne ne se modifie pas
/// et ne s'archive pas ». Il NE RESTE PAS local au poste qui détient l'e-MCF : une trace fiscale qui ne vivrait que sur une caisse disparaîtrait avec son disque, et la Direction lit le
/// journal de toutes les caisses à la mère. Ce qui reste au poste détenteur, c'est la CERTIFICATION (l'appareil ou le compte e-MCF et son jeton) : le jeton n'entre jamais dans une
/// ligne du journal (`epurerJeton`), chaque ligne porte le poste qui l'a écrite (`jfDernierNim(poste:)` ne mélange pas les caisses), et son identifiant porte l'étiquette du poste.
const syncV3AjoutSeul = <String>['journalFiscal'];

/// Famille R (la mère seule écrit, publiée avec la configuration). Des écrans de CONFIGURATION (organisation, rappels) ; `chambres`, déjà R à la mère, n'était pas publiée.
const syncV3ConfigurationMere = <String>['specialites', 'fonctions', 'rappels', 'chambres'];

/// Ce qui reste PROPRE au poste, et pourquoi (une collection absente de cette table ET des familles est un oubli, `tout_synchroniser_test` le mesure).
const syncV3LocalesAuPoste = <String, String>{
  'codesAppairage': 'technique : appairage du poste',
  'codesSecours': 'technique : codes de secours du poste',
  'etatSecours': 'technique : état du mode secours du poste',
  'conflitsPair': 'technique : conflits vus par l’échange entre pairs (déduits)',
  'pontEtat': 'technique : état du pont d’activité du poste',
  'plagesCodes': 'les plages de numéros détenues PAR CE poste (la mère tient sa propre table)',
  'sessionsUtilisateur': 'sessions ouvertes sur CE poste',
  'brouillonsVerrou': 'saisies d’une fenêtre fermée par le verrouillage de session : jamais synchronisées, effacées à la reprise ou au changement de compte',
  'tentativesConnexion': 'tentatives de connexion sur CE poste (le haché voyage, lui, dans `identifiants`)',
  'fileOcr': 'file de lecture des scans propre au poste (les lectures voyagent, `lecturesOcr`)',
  'notifications': 'chaque poste les DÉDUIT des mêmes données ; synchronisées, elles se doubleraient',
  'favorisEtats': 'choix personnel de l’agent sur ce poste',
  'lotsPrimes': 'sa validation doit être écrite par la mère seule (genre de dépôt à créer) : décision du 07/12/2026',
  'modulesManifeste': 'engendré du manifeste livré, identique partout',
  'rolesBase': 'engendré de la matrice livrée, identique partout',
  'reglages': 'réglages de l’affichage du poste',
  'audit': 'journal d’audit du poste ; la mère tient le sien',
  'attestationsCle': 'la mère seule : attestations de la clé de la clinique',
  'fichiersSauvegarde': 'la mère seule : registre de ses sauvegardes',
  'miseEnService': 'la mère seule : mise en service d’une base importée',
  'support': 'graine de l’éditeur (assistance), identique partout',
  'tachesPlanifiees': 'exploitation de la mère (tâches planifiées de son service)',
  'executionsTaches': 'exploitation de la mère (exécutions de ses tâches)',
  'lotsImport': 'technique : lot d’import en cours sur ce poste (la demande voyage, `demandesImport`)',
  'lotsImportation': 'technique : lot d’import en cours sur ce poste',
  'piecesMisesDeCote': 'pièces écartées à la réception par CE poste (dites à l’écran)',
  'piecesMobile': 'transcription des pièces des téléphones sur ce poste',
  'referentiels': 'référentiels statiques livrés, identiques partout',
  'exercices': 'fiches déterministes `EXO-AAAA`, amorcées par chaque poste (décision du 17/11/2026)',
};

/// AUCUNE de ces collections ne part vers un téléphone (RG-13) : la liste est lue par la mère à son chemin de lecture du mobile. `chambres` y échappe : elle y allait déjà
/// (« Mon service » lit le plan des chambres), règle existante.
final Set<String> syncV3JamaisMobile = {...syncV3Fiches, ...syncV3AjoutSeul, ...syncV3ConfigurationMere}..remove('chambres');

/// Les DONNÉES SENSIBLES parmi elles (PTME, paie, maternité nominative, transfusion, événements indésirables, déclarations obligatoires) : chiffrées vers le relais comme le reste,
/// filtrées par droits à l'affichage, JAMAIS vers un téléphone. Liste pour la documentation et les tests ; l'exclusion du téléphone porte sur TOUTES ([syncV3JamaisMobile]).
const syncV3Sensibles = <String>[
  'ptme', 'grossesses', 'accouchements', 'naissances', 'avortements', 'soinsApresAvortement', 'planificationFamiliale', 'dossiersObstetricaux', 'deces', 'declarationsMdo',
  'evenementsIndesirables', 'poches', 'donneurs', 'surveillancesTransfusion', 'bulletins', 'avances', 'heuresSup', 'pretsEtudes', 'assurancesPersonnel', 'journalFiscal',
];

// -------------------------------------------------------------------------------------------------------------------------------------------------------------
// LA NUMÉROTATION DES REGISTRES ENTRE POSTES HORS LIGNE
// -------------------------------------------------------------------------------------------------------------------------------------------------------------

/// Comment se calcule le numéro définitif d'un champ de registre.
enum GenreNumeroRegistre {
  /// Une série du référentiel de numérotation (`maternite.naissances`…) : rang suivant de la série, à l'année de la pièce si la série repart à 1 chaque année.
  serie,

  /// Le N° d'ordre ANNUEL du registre des naissances : rang dans l'année (`rangOrdre`, `anneeOrdre` gardés sur la fiche), mis au format de la clinique.
  ordreNaissance,

  /// Le N° d'ordre ANNUEL `NNNN/AA` (registre des avortements).
  ordreAnnuel,
}

/// Une règle de numéro d'un registre : le champ numéroté, sa série (genre [GenreNumeroRegistre.serie]) et le champ qui porte la date de la pièce.
class RegleNumeroRegistre {
  const RegleNumeroRegistre(this.champ, this.genre, {this.serie, this.champDate = 'dateHeure'});
  final String champ;
  final GenreNumeroRegistre genre;
  final String? serie;
  final String champDate;
}

/// LES REGISTRES NUMÉROTÉS (naissances, avortements, SONU, accouchements, décès). Un numéro de registre ne se RÉATTRIBUE jamais et ne se DUPLIQUE pas entre deux postes hors
/// ligne. La solution, la même pour tous :
///  1. un poste RATTACHÉ (fileul ou mère : il a une mère qui numérote) n'invente pas le rang : il écrit un numéro PROVISOIRE propre à lui (`…PROV-<poste>-<instant>-<n>`), qui
///     ne ressemble à aucun numéro et ne peut pas être produit par un autre poste ;
///  2. la MÈRE, à la création de la fiche, attribue le rang DÉFINITIF : le plus grand rang de l'année (archives comprises) + 1, dans l'ordre où les fiches lui parviennent. Le
///     registre reste SÉQUENTIEL SANS TROU (aucune plage réservée qui se perdrait) ; le poste adopte le numéro par le flux (le journal le porte, la fusion à trois voies le prend) ;
///  3. un numéro DÉFINITIF venu d'un poste (version antérieure, poste autonome rattaché ensuite) qui en double un autre n'est jamais renuméroté en silence : la fiche est gardée,
///     le doublon est CONSIGNÉ à la mère (`conflits`) et MARQUÉ au poste (`numeroEnDoublon`) ;
///  4. un poste AUTONOME (sans mère) garde la règle historique (le plus grand rang + 1).
/// Limite dite : hors ligne, la pièce imprimée porte le numéro provisoire ; le numéro du registre papier se reporte au retour de la liaison.
const Map<String, List<RegleNumeroRegistre>> registresNumerotes = {
  'naissances': [
    RegleNumeroRegistre('reference', GenreNumeroRegistre.serie, serie: 'maternite.naissances'),
    RegleNumeroRegistre('numeroOrdre', GenreNumeroRegistre.ordreNaissance),
  ],
  'accouchements': [RegleNumeroRegistre('reference', GenreNumeroRegistre.serie, serie: 'maternite.accouchements')],
  'deces': [RegleNumeroRegistre('reference', GenreNumeroRegistre.serie, serie: 'maternite.deces')],
  'registreSONU': [RegleNumeroRegistre('reference', GenreNumeroRegistre.serie, serie: 'maternite.sonu')],
  'avortements': [RegleNumeroRegistre('numeroOrdre', GenreNumeroRegistre.ordreAnnuel, champDate: 'dateAdmission')],
  // 11/12/2026 : deux caisses ou deux services hors ligne ne doivent pas émettre le même BD ni le même bordereau DASRI.
  'bonsDecaissement': [RegleNumeroRegistre('numero', GenreNumeroRegistre.serie, serie: 'caisse.bons-decaissement', champDate: 'date')],
  'bordereauxDasri': [RegleNumeroRegistre('numero', GenreNumeroRegistre.serie, serie: 'rh.bordereaux-dasri', champDate: 'date')],
};

/// Le champ qui porte le format du N° d'ordre des naissances choisi par la clinique (écrit par le poste avec le numéro provisoire, lu par la mère : elle n'a pas à connaître
/// le paramètre).
const String champFormatNumeroOrdre = 'formatNumeroOrdre';

/// Un numéro de registre provisoire (attribué hors de la mère) ?
bool registreNumeroProvisoire(Object? v) => '${v ?? ''}'.contains('PROV-');

/// Le numéro PROVISOIRE d'un champ de registre écrit par un poste rattaché : `PROV-<suffixe>` (le suffixe porte l'étiquette du poste, l'instant et un compteur du poste).
String registreNumeroProvisoireDe(String suffixe) => 'PROV-$suffixe';

/// LE CARNET d'un champ de registre (nom de la plage de numéros chez la mère et au poste) : `naissances`, `naissances.numeroOrdre`… Le premier champ d'un registre porte le nom de la
/// collection (compatibilité), les suivants `collection.champ`.
String carnetRegistre(String collection, String champ) {
  final regles = registresNumerotes[collection];
  return regles != null && regles.isNotEmpty && regles.first.champ == champ ? collection : '$collection.$champ';
}

/// Les carnets de tous les registres : carnet → (collection, règle).
Map<String, ({String collection, RegleNumeroRegistre regle})> get carnetsRegistres => {
      for (final e in registresNumerotes.entries)
        for (final r in e.value) carnetRegistre(e.key, r.champ): (collection: e.key, regle: r)
    };

/// L'année d'une fiche de registre pour la règle [r] (date de la pièce), ou [repli].
int anneeRegistre(RegleNumeroRegistre r, Map<String, Object?> f, {required int repli}) => DateTime.tryParse('${f[r.champDate] ?? ''}')?.year ?? repli;

/// Le RANG d'un numéro de registre définitif dans son année, ou `null` (provisoire, vide, autre année, illisible).
int? registreRangDe(RegleNumeroRegistre r, Object? valeur, {required int annee, String? format}) {
  final v = '${valeur ?? ''}'.trim();
  if (v.isEmpty || registreNumeroProvisoire(v)) return null;
  switch (r.genre) {
    case GenreNumeroRegistre.serie:
      try {
        return Numerotation.serie(r.serie!, date: '$annee-06-30').rangDe(v, an: annee);
      } catch (_) {
        return null;
      }
    case GenreNumeroRegistre.ordreNaissance:
      final f = (format ?? '').contains('{n}') ? format! : matFormatNumeroNaissanceGraine;
      final motif = RegExp('^${RegExp.escape(f).replaceAll(RegExp.escape('{n}'), r'(\d+)').replaceAll(RegExp.escape('{aaaa}'), '$annee')}\$');
      final m = motif.firstMatch(v);
      return m == null ? null : int.tryParse(m.group(1)!);
    case GenreNumeroRegistre.ordreAnnuel:
      final m = RegExp(r'^(\d+)/(\d{2})$').firstMatch(v);
      return m == null || m.group(2) != '$annee'.substring(2) ? null : int.tryParse(m.group(1)!);
  }
}

/// Le NUMÉRO du rang [rang] de l'année de [date] pour la règle [r] (format de la clinique [format] pour le N° d'ordre des naissances).
String registreNumeroDuRang(RegleNumeroRegistre r, int rang, {required DateTime date, String? format}) {
  switch (r.genre) {
    case GenreNumeroRegistre.serie:
      return numeroFormate(r.serie!, date: date.toIso8601String(), rang: rang);
    case GenreNumeroRegistre.ordreNaissance:
      final f = (format ?? '').contains('{n}') ? format! : matFormatNumeroNaissanceGraine;
      return f.replaceAll('{n}', '$rang').replaceAll('{aaaa}', '${date.year}');
    case GenreNumeroRegistre.ordreAnnuel:
      return '${rang.toString().padLeft(4, '0')}/${'${date.year}'.substring(2)}';
  }
}

/// Le plus grand rang de l'année [annee] porté par [existantes] (archives comprises) pour la règle [r] ; le rang gardé (`rangOrdre`) fait foi pour le N° d'ordre des naissances.
int registreRangMaximal(RegleNumeroRegistre r, Iterable<Map<String, Object?>> existantes, {required int annee}) {
  var max = 0;
  for (final f in existantes) {
    int? k;
    if (r.genre == GenreNumeroRegistre.ordreNaissance && '${f['anneeOrdre'] ?? ''}' == '$annee') {
      k = f['rangOrdre'] is num ? (f['rangOrdre'] as num).toInt() : int.tryParse('${f['rangOrdre'] ?? ''}');
    }
    k ??= registreRangDe(r, f[r.champ], annee: annee, format: '${f[champFormatNumeroOrdre] ?? ''}');
    if (k != null && k > max) max = k;
  }
  return max;
}

/// LES NUMÉROS DÉFINITIFS qu'attribue la MÈRE à la création d'une fiche de registre [collection] dont les [champs] portent des numéros PROVISOIRES : rend les champs à écrire
/// (le numéro, et pour le N° d'ordre des naissances son rang et son année ; le numéro provisoire est gardé dans `numeroProvisoire` : la pièce imprimée avec lui est à rééditer).
/// [existantes] : toutes les fiches de la collection chez la mère, archives comprises (un numéro ne se réutilise jamais). [plagesReservees] : les PLAGES DE SECOURS attribuées aux
/// postes (10/12/2026) — un rang réservé à un poste n'est jamais donné par la mère. [maintenant] : la date de repli. Un champ déjà définitif n'est jamais réécrit.
Map<String, Object?> registreNumerosDefinitifs(String collection, Map<String, Object?> champs, Iterable<Map<String, Object?>> existantes,
    {required DateTime maintenant, Iterable<PlageNumeros> plagesReservees = const []}) {
  final regles = registresNumerotes[collection];
  if (regles == null) return const {};
  final out = <String, Object?>{};
  final fiches = [for (final f in existantes) f];
  for (final r in regles) {
    if (!registreNumeroProvisoire(champs[r.champ])) continue;
    final date = DateTime.tryParse('${champs[r.champDate] ?? ''}') ?? maintenant;
    final format = '${champs[champFormatNumeroOrdre] ?? ''}';
    final carnet = carnetRegistre(collection, r.champ);
    var rang = registreRangMaximal(r, fiches, annee: date.year) + 1;
    // Un rang d'une plage de secours d'un poste n'est jamais donné : on saute la plage entière.
    var saute = true;
    while (saute) {
      saute = false;
      for (final p in plagesReservees) {
        if (p.nom == carnet && p.annee == date.year && rang >= p.debut && rang <= p.fin) {
          rang = p.fin + 1;
          saute = true;
        }
      }
    }
    out['${r.champ}Provisoire'] = champs[r.champ];
    out[r.champ] = registreNumeroDuRang(r, rang, date: date, format: format);
    if (r.genre == GenreNumeroRegistre.ordreNaissance) {
      out['rangOrdre'] = rang;
      out['anneeOrdre'] = date.year;
    }
  }
  return out;
}

/// LES RANGS NON UTILISÉS des plages de secours CLOSES (10/12/2026) : chaque rang d'une plage [plages] de l'année [annee] qu'aucune fiche de [existantes] ne porte est un TROU
/// JUSTIFIÉ du registre — jamais un doublon, jamais un numéro perdu en silence. Rend, par rang, le carnet, le numéro et le motif à inscrire au registre.
List<({String carnet, String collection, String champ, int annee, int rang, String numero, String appareil, String motif})> registreRangsNonUtilises(
    Iterable<PlageNumeros> plages, Iterable<Map<String, Object?>> existantes, {required int annee, String Function(String appareil)? nomPoste}) {
  final out = <({String carnet, String collection, String champ, int annee, int rang, String numero, String appareil, String motif})>[];
  final carnets = carnetsRegistres;
  for (final p in plages) {
    final c = carnets[p.nom];
    if (c == null || p.annee != annee) continue;
    final pris = <int>{
      for (final f in existantes)
        if (registreRangDe(c.regle, f[c.regle.champ], annee: annee, format: '${f[champFormatNumeroOrdre] ?? ''}') case final k?) k
    };
    final format = [for (final f in existantes) '${f[champFormatNumeroOrdre] ?? ''}'].where((x) => x.contains('{n}')).firstOrNull;
    for (var k = p.debut; k <= p.fin; k++) {
      if (pris.contains(k)) continue;
      final poste = nomPoste?.call(p.appareil) ?? p.appareil;
      out.add((
        carnet: p.nom,
        collection: c.collection,
        champ: c.regle.champ,
        annee: annee,
        rang: k,
        numero: registreNumeroDuRang(c.regle, k, date: DateTime(annee, 12, 31), format: format),
        appareil: p.appareil,
        motif: 'Rang réservé au poste $poste (plage de secours ${p.debut}–${p.fin}), non utilisé : aucun registre papier ne porte ce numéro.',
      ));
    }
  }
  return out;
}

/// La collection où la mère inscrit les rangs non utilisés (famille A : la mère écrit, tous les postes lisent ; jamais vers un téléphone).
const String colRangsNonUtilises = 'rangsNonUtilises';

/// L'identifiant (déterministe : une seule inscription par rang) d'un rang non utilisé.
String idRangNonUtilise(String carnet, int annee, int rang) => 'RNU-$carnet-$annee-$rang';

/// LE RÉGLAGE de la taille d'une plage de secours, par registre et par poste (graine « à valider »).
const String cleTaillePlageSecoursRegistres = 'maternite.registres.taillePlageSecours';

/// La graine de ce réglage : 10 numéros par registre et par poste (proposition à valider par la Direction).
const int taillePlageSecoursRegistresGraine = 10;

/// Les numéros DÉFINITIFS de [champs] (registre [collection]) déjà portés par une AUTRE fiche de [autres] : `champ -> numéro`. La mère consigne chaque doublon (conflit nommé), elle
/// ne renumérote jamais en silence.
Map<String, String> registreNumerosEnDoublon(String collection, Map<String, Object?> champs, Iterable<Map<String, Object?>> autres) {
  final regles = registresNumerotes[collection];
  if (regles == null) return const {};
  final out = <String, String>{};
  for (final r in regles) {
    final v = '${champs[r.champ] ?? ''}'.trim();
    if (v.isEmpty || registreNumeroProvisoire(v)) continue;
    if (autres.any((a) => '${a[r.champ] ?? ''}'.trim() == v)) out[r.champ] = v;
  }
  return out;
}
