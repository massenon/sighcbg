/// RESSOURCES HUMAINES, second lot de compléments (Direction, 06/12/2026, `docs/modifications/rh-v2-06-12.md`, « Ce qui reste ») : agent sorti écarté des listes de saisie,
/// duplication et publication du planning, lot mensuel des primes (import depuis le planning validé, primes de rendement et indemnités, validation verrouillée, export vers la
/// paie), demande de congé de l'agent, campagnes d'évaluation, journal des vacations des prestataires, lot de badges imprimés, type de contrat en cours. Dart pur ; symboles
/// préfixés `rh2`. Un refus se nomme (`code`, `motif`, `geste`) ; aucun montant, aucun nombre de jours n'est inventé : ce qui n'a pas de source se saisit.
library;

import 'dart:convert';

import '../documents/doc_sha256.dart' show docSha256;
import 'rh_v2_regles.dart';

String _t(Object? v) => '${v ?? ''}'.trim();
bool _vrai(Object? v) => _t(v).isNotEmpty;
bool _archive(FicheRh2 f) => f['statut'] == 'archive';

/// Un montant lu (entier gardé entier : la paie reçoit « 2000 », jamais « 2000.0 ») ; `null` si vide ou illisible.
num? _montant(Object? v) {
  if (v is num) return v.isFinite ? v : null;
  final s = _t(v).replaceAll(RegExp(r'[\s  ]'), '').replaceAll(',', '.');
  if (s.isEmpty) return null;
  return int.tryParse(s) ?? double.tryParse(s);
}

DateTime? _utc(Object? v) {
  final j = rh2Jour(v);
  if (j.isEmpty) return null;
  final p = j.split('-');
  return DateTime.utc(int.parse(p[0]), int.parse(p[1]), int.parse(p[2]));
}

String _iso(DateTime d) => rh2Jour(d);

/// « AAAA-MM » valide, sinon vide.
String rh2Mois(Object? v) {
  final s = _t(v);
  final m = RegExp(r'^(\d{4})-(\d{2})').firstMatch(s);
  if (m == null) return '';
  final mo = int.parse(m.group(2)!);
  return mo >= 1 && mo <= 12 ? '${m.group(1)}-${m.group(2)}' : '';
}

// ---------------------------------------------------------------------------------------------------------------------
// AGENT SORTI : écarté des listes de saisie (planning, primes, événements, badges…), jamais effacé (RG-14).
// ---------------------------------------------------------------------------------------------------------------------

/// L'agent est-il SORTI à la date [date] (« AAAA-MM-JJ ») ? Le jour de la sortie est le dernier jour en poste (même lecture que l'assurance du personnel) : sorti À PARTIR du
/// lendemain. Un départ clôturé sans date, ou une fiche marquée `statutEmploi: sorti` sans date, est lu sorti. Une fiche archivée n'est jamais proposée non plus.
bool rh2AgentSorti(FicheRh2 agent, {required String date}) {
  final sortie = rh2Jour(agent['dateSortie']);
  if (sortie.isNotEmpty) return sortie.compareTo(rh2Jour(date)) < 0;
  return agent['statutEmploi'] == 'sorti' || _vrai(agent['departClotureLe']);
}

/// LE FILTRE PARTAGÉ des listes de saisie : les agents ni archivés ni sortis à [date].
List<FicheRh2> rh2AgentsProposables(Iterable<FicheRh2> personnel, {required String date}) => [
      for (final a in personnel)
        if (!_archive(a) && !rh2AgentSorti(a, date: date)) a
    ];

/// Le refus nommé d'une saisie pour un agent sorti (une voie qui n'a pas pris la liste filtrée : import, dépôt, mobile).
RefusRh2? rh2RefusAgentSorti(FicheRh2? agent, {required Object? date}) {
  if (agent == null) return null;
  final d = rh2Jour(date);
  if (d.isEmpty || !rh2AgentSorti(agent, date: d)) return null;
  final s = rh2Jour(agent['dateSortie']);
  return RefusRh2('AGENT_SORTI', '${_t(agent['nomComplet']).isEmpty ? 'Cet agent' : agent['nomComplet']} a quitté l’établissement${s.isEmpty ? '' : ' le ${_fr(s)}'} : aucune saisie ne lui est plus rattachée après sa sortie.',
      'Choisir un agent en poste, ou corriger la date de sortie à sa fiche.');
}

String _fr(String j) {
  final p = j.split('-');
  return p.length == 3 ? '${p[2]}/${p[1]}/${p[0]}' : j;
}

// ---------------------------------------------------------------------------------------------------------------------
// PLANNING : dupliquer une semaine, publier une semaine.
// ---------------------------------------------------------------------------------------------------------------------

/// Le lundi de la semaine d'une date (« AAAA-MM-JJ »), vide si illisible.
String rh2LundiDe(Object? date) {
  final d = _utc(date);
  if (d == null) return '';
  return _iso(d.subtract(Duration(days: d.weekday - 1)));
}

/// Les sept jours d'une semaine à partir de son lundi.
List<String> rh2JoursSemaine(String lundi) {
  final d = _utc(lundi);
  if (d == null) return const [];
  return [for (var i = 0; i < 7; i++) _iso(d.add(Duration(days: i)))];
}

/// Une vacation COMPTE-t-elle (validée, ou d'avant le circuit) ? Une vacation « à valider » ne se duplique ni ne se publie.
bool _validee(FicheRh2 v) => !_vrai(v['validationEtat']) || v['validationEtat'] == 'validee';

/// Une ligne du bilan de la duplication.
typedef Rh2LigneDuplication = ({Object? employeId, String employe, String date, String type, String etat, String? code, String? motif});

/// DUPLIQUER LA SEMAINE : chaque vacation VALIDÉE de la semaine [lundiSource] est proposée sept jours plus loin, sur la semaine [lundiCible]. Rien n'est écrasé : un jour déjà
/// occupé, un agent sorti à la date, un congé validé sous une vacation de travail ([deTravail]) sont écartés et NOMMÉS. Les vacations à poser passent ensuite par le contrôle
/// du moteur (repos, régime), une par une. Refus : semaines illisibles, identiques, semaine source vide, semaine cible publiée.
({RefusRh2? refus, List<Rh2LigneDuplication> aPoser, List<Rh2LigneDuplication> ecartees}) rh2DupliquerSemaine({
  required Object? lundiSource,
  required Object? lundiCible,
  required Iterable<FicheRh2> planning,
  required Iterable<FicheRh2> personnel,
  required Iterable<FicheRh2> conges,
  required bool Function(Object? type) deTravail,
  Iterable<FicheRh2> publications = const [],
}) {
  ({RefusRh2? refus, List<Rh2LigneDuplication> aPoser, List<Rh2LigneDuplication> ecartees}) non(String c, String m, String g) => (refus: RefusRh2(c, m, g), aPoser: const [], ecartees: const []);
  final src = rh2LundiDe(lundiSource), dst = rh2LundiDe(lundiCible);
  if (src.isEmpty || dst.isEmpty) return non('DUPLICATION_SEMAINE_REQUISE', 'La semaine à recopier et la semaine de destination sont obligatoires.', 'Choisir les deux semaines.');
  if (src == dst) return non('DUPLICATION_MEME_SEMAINE', 'La semaine de destination est la semaine recopiée.', 'Choisir une autre semaine de destination.');
  final pub = rh2PublicationEnVigueur(dst, publications);
  if (pub != null) {
    return non('DUPLICATION_SEMAINE_PUBLIEE', 'La semaine du ${_fr(dst)} est déjà publiée (version ${pub['version']}) : la recopier par-dessus changerait un planning annoncé aux agents.',
        'Modifier la semaine vacation par vacation ; la republier ensuite.');
  }
  final joursSrc = rh2JoursSemaine(src).toSet();
  final decal = _utc(dst)!.difference(_utc(src)!).inDays;
  final agents = {for (final a in personnel) _t(a['id']): a};
  final occupes = <String>{for (final v in planning) if (!_archive(v)) '${v['employeId']}|${rh2Jour(v['date'])}'};
  final source = [for (final v in planning) if (!_archive(v) && _validee(v) && joursSrc.contains(rh2Jour(v['date']))) v]
    ..sort((a, b) => '${rh2Jour(a['date'])}|${a['employe']}'.compareTo('${rh2Jour(b['date'])}|${b['employe']}'));
  if (source.isEmpty) return non('DUPLICATION_SOURCE_VIDE', 'La semaine du ${_fr(src)} ne porte aucune vacation validée à recopier.', 'Choisir une semaine déjà planifiée.');
  final aPoser = <Rh2LigneDuplication>[], ecartees = <Rh2LigneDuplication>[];
  for (final v in source) {
    final date = _iso(_utc(v['date'])!.add(Duration(days: decal)));
    final id = v['employeId'];
    final agent = agents[_t(id)];
    final nom = _t(agent?['nomComplet'] ?? v['employe']);
    final type = _t(v['type']);
    Rh2LigneDuplication l(String etat, [String? code, String? motif]) => (employeId: id, employe: nom, date: date, type: type, etat: etat, code: code, motif: motif);
    if (agent == null || _archive(agent)) {
      ecartees.add(l('ecartee', 'AGENT_INTROUVABLE', 'L’agent n’est plus au personnel.'));
      continue;
    }
    final sorti = rh2RefusAgentSorti(agent, date: date);
    if (sorti != null) {
      ecartees.add(l('ecartee', sorti.code, sorti.motif));
      continue;
    }
    if (occupes.contains('$id|$date')) {
      ecartees.add(l('ecartee', 'JOUR_OCCUPE', 'Une vacation existe déjà ce jour : elle n’est jamais écrasée.'));
      continue;
    }
    final conge = rh2RefusVacationSurConge(employeId: id, date: date, vacationDeTravail: deTravail(type), conges: conges);
    if (conge != null) {
      ecartees.add(l('ecartee', conge.code, conge.motif));
      continue;
    }
    aPoser.add(l('a_poser'));
  }
  return (refus: null, aPoser: aPoser, ecartees: ecartees);
}

/// L'EMPREINTE d'une semaine de planning (vacations validées : agent, jour, type) : elle dit si la semaine a changé depuis sa publication.
String rh2EmpreinteSemaine(String lundi, Iterable<FicheRh2> planning) {
  final jours = rh2JoursSemaine(rh2LundiDe(lundi)).toSet();
  final l = [for (final v in planning) if (!_archive(v) && _validee(v) && jours.contains(rh2Jour(v['date']))) '${v['employeId']}|${rh2Jour(v['date'])}|${v['type']}']..sort();
  return docSha256(utf8.encode(l.join('\n'))).substring(0, 16);
}

/// La publication EN VIGUEUR d'une semaine (la dernière version), ou `null`.
FicheRh2? rh2PublicationEnVigueur(Object? lundi, Iterable<FicheRh2> publications) {
  final s = rh2LundiDe(lundi);
  FicheRh2? r;
  for (final p in publications) {
    if (_archive(p) || p['semaine'] != s) continue;
    if (r == null || ((p['version'] as num?) ?? 0) > ((r['version'] as num?) ?? 0)) r = p;
  }
  return r;
}

/// L'état de publication d'une semaine : `non_publiee`, `publiee`, ou `modifiee` (changée depuis sa dernière publication : à republier).
const rh2EtatsPublication = <Rh2Choix>[
  Rh2Choix('non_publiee', 'Non publiée', 'neutral'),
  Rh2Choix('publiee', 'Publiée', 'success'),
  Rh2Choix('modifiee', 'Modifiée depuis la publication', 'warning'),
];

String rh2EtatPublication(Object? lundi, Iterable<FicheRh2> planning, Iterable<FicheRh2> publications) {
  final p = rh2PublicationEnVigueur(lundi, publications);
  if (p == null) return 'non_publiee';
  return p['empreinte'] == rh2EmpreinteSemaine(rh2LundiDe(lundi), planning) ? 'publiee' : 'modifiee';
}

/// PUBLIER LA SEMAINE : la fiche de publication (collection `publicationsPlanning`), versionnée ; une publication ne se réécrit jamais, la suivante prend le numéro d'après.
/// Refus : semaine vide, vacations encore « à valider » (une publication n'annonce que du validé), semaine déjà publiée sans changement, auteur absent.
({RefusRh2? refus, FicheRh2? publication}) rh2PublierSemaine({
  required Object? lundi,
  required Iterable<FicheRh2> planning,
  required Iterable<FicheRh2> publications,
  required String auteur,
  required String instant,
}) {
  ({RefusRh2? refus, FicheRh2? publication}) non(String c, String m, String g) => (refus: RefusRh2(c, m, g), publication: null);
  final s = rh2LundiDe(lundi);
  if (s.isEmpty) return non('PUBLICATION_SEMAINE_REQUISE', 'La semaine à publier est obligatoire.', 'Choisir la semaine.');
  if (_t(auteur).isEmpty) return non('PUBLICATION_AUTEUR_REQUIS', 'Aucune action n’est anonyme : la publication porte son auteur.', 'Ouvrir une session nominative.');
  final jours = rh2JoursSemaine(s).toSet();
  final semaine = [for (final v in planning) if (!_archive(v) && jours.contains(rh2Jour(v['date']))) v];
  if (semaine.isEmpty) return non('PUBLICATION_SEMAINE_VIDE', 'La semaine du ${_fr(s)} ne porte aucune vacation : il n’y a rien à publier.', 'Planifier la semaine d’abord.');
  final enAttente = semaine.where((v) => !_validee(v)).length;
  if (enAttente > 0) {
    return non('PUBLICATION_VACATIONS_A_VALIDER', '$enAttente vacation(s) de la semaine du ${_fr(s)} attendent encore leur validation : une publication n’annonce que le planning validé.',
        'Faire valider (ou retirer) ces vacations, puis publier.');
  }
  final empreinte = rh2EmpreinteSemaine(s, planning);
  final avant = rh2PublicationEnVigueur(s, publications);
  if (avant != null && avant['empreinte'] == empreinte) {
    return non('PUBLICATION_INCHANGEE', 'La semaine du ${_fr(s)} est déjà publiée (version ${avant['version']}) et n’a pas changé depuis.', 'Rien à faire.');
  }
  return (
    refus: null,
    publication: <String, Object?>{
      'semaine': s,
      'du': s,
      'au': rh2JoursSemaine(s).last,
      'version': ((avant?['version'] as num?) ?? 0).toInt() + 1,
      'vacations': semaine.length,
      'empreinte': empreinte,
      'publieLe': instant,
      'publiePar': _t(auteur),
    }
  );
}

// ---------------------------------------------------------------------------------------------------------------------
// PRIMES : lot mensuel (import du planning validé, rendement et indemnités saisis, validation verrouillée), export vers la paie.
// ---------------------------------------------------------------------------------------------------------------------

/// Les deux types de prime SAISIE ajoutés aux primes de garde et de permanence (Direction, 06/12/2026) : aucun montant proposé.
const rh2TypesPrimeVariable = <Rh2Choix>[Rh2Choix('rendement', 'Prime de rendement', 'info'), Rh2Choix('indemnite', 'Indemnité', 'neutral')];

const rh2EtatsLotPrimes = <Rh2Choix>[Rh2Choix('brouillon', 'En préparation', 'warning'), Rh2Choix('valide', 'Validé — verrouillé', 'success')];

/// Le lot d'un mois (le plus récent non archivé), ou `null`.
FicheRh2? rh2LotPrimesDuMois(Iterable<FicheRh2> lots, Object? mois) {
  final m = rh2Mois(mois);
  for (final l in lots) {
    if (!_archive(l) && l['mois'] == m) return l;
  }
  return null;
}

RefusRh2? _lotVerrouille(Iterable<FicheRh2> lots, String mois) {
  final l = rh2LotPrimesDuMois(lots, mois);
  if (l == null || l['etat'] != 'valide') return null;
  return RefusRh2('PRIME_LOT_VERROUILLE', 'Le lot des primes de $mois est validé (par ${l['validePar'] ?? '—'}) : il est verrouillé, plus rien ne s’y ajoute ni ne s’y modifie.',
      'Reporter la prime sur le mois suivant.');
}

/// Le contrôle d'une prime SAISIE (rendement ou indemnité) d'un agent pour un mois.
RefusRh2? rh2ControlerPrimeVariable(FicheRh2 p, {Iterable<FicheRh2> lots = const []}) {
  if (!_vrai(p['employeId'])) return const RefusRh2('PRIME_AGENT_REQUIS', 'La prime concerne un agent.', 'Choisir l’agent.');
  final m = rh2Mois(p['mois']);
  if (m.isEmpty) return const RefusRh2('PRIME_MOIS_REQUIS', 'Le mois de la prime est obligatoire (AAAA-MM).', 'Saisir le mois.');
  if (!rh2TypesPrimeVariable.any((t) => t.id == p['type'])) return const RefusRh2('PRIME_TYPE_REQUIS', 'Le type est obligatoire : prime de rendement ou indemnité.', 'Choisir le type.');
  if (!_vrai(p['libelle'])) return const RefusRh2('PRIME_LIBELLE_REQUIS', 'L’intitulé de la prime est obligatoire (il figure au bulletin).', 'Saisir l’intitulé.');
  final mt = _montant(p['montant']);
  if (mt == null || mt <= 0) return const RefusRh2('PRIME_MONTANT_REQUIS', 'Le montant est obligatoire et positif : aucun montant n’est proposé par le logiciel.', 'Saisir le montant décidé.');
  if (!_vrai(p['motif'])) return const RefusRh2('PRIME_MOTIF_REQUIS', 'Le motif de la prime est obligatoire (qui l’a décidée, pourquoi).', 'Saisir le motif.');
  return _lotVerrouille(lots, m);
}

/// IMPORTER DEPUIS LES STATISTIQUES DE GARDE : le lot du mois reçoit la photographie des primes de garde et de permanence calculées du planning validé ([acquises] : une
/// ligne par agent, `employeId`, `matricule`, `employe`, `gardes`, `primeGarde`, `permanences`, `primePermanence`, `primesFixes`, `honoraireRegime`). Un lot validé ne se
/// réimporte pas ; un lot en préparation est remplacé (nouvelle photographie, même lot).
({RefusRh2? refus, FicheRh2? patch}) rh2ImporterPrimesGardes({
  required Object? mois,
  required Iterable<FicheRh2> acquises,
  required Iterable<FicheRh2> lots,
  required String auteur,
  required String instant,
}) {
  final m = rh2Mois(mois);
  if (m.isEmpty) return (refus: const RefusRh2('PRIME_MOIS_REQUIS', 'Le mois du lot est obligatoire (AAAA-MM).', 'Choisir le mois.'), patch: null);
  if (_t(auteur).isEmpty) return (refus: const RefusRh2('LOT_AUTEUR_REQUIS', 'Aucune action n’est anonyme : l’import porte son auteur.', 'Ouvrir une session nominative.'), patch: null);
  final v = _lotVerrouille(lots, m);
  if (v != null) return (refus: v, patch: null);
  num n(Object? x) => _montant(x) ?? 0;
  final lignes = [
    for (final a in acquises)
      if (n(a['primeGarde']) + n(a['primePermanence']) + n(a['primesFixes']) + n(a['honoraireRegime']) != 0 || n(a['gardes']) + n(a['permanences']) != 0)
        <String, Object?>{
          'employeId': a['employeId'] ?? a['id'],
          'matricule': a['matricule'],
          'employe': a['employe'],
          'gardes': n(a['gardes']),
          'primeGarde': n(a['primeGarde']),
          'permanences': n(a['permanences']),
          'primePermanence': n(a['primePermanence']),
          'primesFixes': n(a['primesFixes']),
          'honoraireRegime': n(a['honoraireRegime']),
        }
  ];
  if (lignes.isEmpty) {
    return (refus: RefusRh2('LOT_IMPORT_VIDE', 'Le planning validé de $m ne donne aucune garde, permanence ni prime fixe à importer.', 'Valider le planning du mois, ou vérifier la grille des primes.'), patch: null);
  }
  return (refus: null, patch: <String, Object?>{'mois': m, 'etat': 'brouillon', 'lignesGardes': lignes, 'importeLe': instant, 'importePar': _t(auteur), 'preparePar': _t(auteur)});
}

/// Le total d'une ligne importée (gardes, permanences, primes fixes, honoraire de régime).
num rh2TotalLigneGardes(FicheRh2 l) => [for (final k in ['primeGarde', 'primePermanence', 'primesFixes', 'honoraireRegime']) _montant(l[k]) ?? 0].fold<num>(0, (a, b) => a + b);

/// VALIDER LE LOT MENSUEL : jamais par celui qui l'a préparé (séparation des tâches) ; la validation fige la photographie (lignes importées ET primes saisies du mois) et
/// VERROUILLE le mois. Rend le patch du lot.
({RefusRh2? refus, FicheRh2? patch}) rh2ValiderLotPrimes(FicheRh2? lot, {required Iterable<FicheRh2> variables, required String auteur, required String instant}) {
  ({RefusRh2? refus, FicheRh2? patch}) non(String c, String m, String g) => (refus: RefusRh2(c, m, g), patch: null);
  if (lot == null) return non('LOT_INTROUVABLE', 'Aucun lot de primes n’est préparé pour ce mois.', 'Importer d’abord les primes depuis le planning validé.');
  if (lot['etat'] == 'valide') return non('LOT_DEJA_VALIDE', 'Le lot de ${lot['mois']} est déjà validé (par ${lot['validePar'] ?? '—'}).', 'Rien à faire.');
  if (_t(auteur).isEmpty) return non('LOT_AUTEUR_REQUIS', 'Aucune action n’est anonyme : la validation porte son auteur.', 'Ouvrir une session nominative.');
  if (_t(auteur) == _t(lot['preparePar'])) {
    return non('LOT_AUTO_VALIDATION', 'Le lot a été préparé par ${lot['preparePar']} : celui qui prépare un lot ne le valide pas.', 'Faire valider le lot par un autre agent habilité.');
  }
  final m = '${lot['mois']}';
  final saisies = [
    for (final v in variables)
      if (!_archive(v) && rh2Mois(v['mois']) == m)
        <String, Object?>{'id': v['id'], 'employeId': v['employeId'], 'employe': v['employe'], 'type': v['type'], 'libelle': v['libelle'], 'montant': _montant(v['montant']) ?? 0, 'motif': v['motif']}
  ];
  final lignes = [for (final l in (lot['lignesGardes'] as List? ?? const [])) (l as Map).cast<String, Object?>()];
  if (lignes.isEmpty && saisies.isEmpty) return non('LOT_VIDE', 'Le lot de $m ne porte aucune prime.', 'Importer les primes du planning ou saisir une prime.');
  final total = lignes.fold<num>(0, (a, l) => a + rh2TotalLigneGardes(l)) + saisies.fold<num>(0, (a, s) => a + ((s['montant'] as num?) ?? 0));
  return (refus: null, patch: <String, Object?>{'etat': 'valide', 'validePar': _t(auteur), 'valideLe': instant, 'lignesVariables': saisies, 'total': total});
}

/// Une ligne de prime transmise à la paie.
typedef Rh2PrimePaie = ({Object? employeId, String type, String libelle, num montant, String reference});

/// L'EXPORT VERS LA PAIE : les primes d'un mois telles que le lot VALIDÉ les a figées (aucun recalcul) — gardes, permanences, primes fixes, honoraire de régime, rendement,
/// indemnités — pour un agent ([employeId]) ou pour tous. `valide: false` (et aucune ligne) tant que le lot du mois n'est pas validé : la paie ne lit jamais un brouillon.
({bool valide, String? reference, List<Rh2PrimePaie> lignes}) rh2PrimesPourPaie(Iterable<FicheRh2> lots, {required Object? mois, Object? employeId}) {
  final lot = rh2LotPrimesDuMois(lots, mois);
  if (lot == null || lot['etat'] != 'valide') return (valide: false, reference: null, lignes: const []);
  final ref = _t(lot['reference']).isEmpty ? _t(lot['id']) : _t(lot['reference']);
  bool pour(Object? id) => employeId == null || _t(id) == _t(employeId);
  final out = <Rh2PrimePaie>[];
  const libelles = {'primeGarde': 'Primes de garde', 'primePermanence': 'Primes de permanence', 'primesFixes': 'Primes fixes', 'honoraireRegime': 'Honoraire de régime'};
  for (final x in (lot['lignesGardes'] as List? ?? const [])) {
    final l = (x as Map).cast<String, Object?>();
    if (!pour(l['employeId'])) continue;
    for (final e in libelles.entries) {
      final mt = _montant(l[e.key]) ?? 0;
      if (mt != 0) out.add((employeId: l['employeId'], type: e.key, libelle: e.value, montant: mt, reference: ref));
    }
  }
  for (final x in (lot['lignesVariables'] as List? ?? const [])) {
    final l = (x as Map).cast<String, Object?>();
    if (!pour(l['employeId'])) continue;
    final mt = _montant(l['montant']) ?? 0;
    if (mt != 0) out.add((employeId: l['employeId'], type: _t(l['type']), libelle: _t(l['libelle']), montant: mt, reference: ref));
  }
  return (valide: true, reference: ref, lignes: out);
}

// ---------------------------------------------------------------------------------------------------------------------
// MON ESPACE : la demande de congé de l'agent.
// ---------------------------------------------------------------------------------------------------------------------

/// La DEMANDE DE CONGÉ saisie par l'agent pour lui-même : nature, dates (fin ≥ début), motif ; refusée si elle chevauche un congé du même agent déjà accordé ou en attente.
RefusRh2? rh2ControlerDemandeConge(FicheRh2 d, {required Object? employeId, required Iterable<FicheRh2> conges}) {
  if (!_vrai(employeId)) return const RefusRh2('CONGE_AGENT_NON_IDENTIFIE', 'La session ne correspond à aucun agent du personnel.', 'Se connecter avec son compte nominatif.');
  if (!_vrai(d['nature'])) return const RefusRh2('CONGE_NATURE_REQUISE', 'La nature du congé est obligatoire.', 'Choisir la nature.');
  final a = rh2Jour(d['dateDebut']), b = rh2Jour(d['dateFin']);
  if (a.isEmpty || b.isEmpty) return const RefusRh2('CONGE_DATES_REQUISES', 'Les dates de début et de fin sont obligatoires.', 'Saisir les deux dates.');
  if (b.compareTo(a) < 0) return const RefusRh2('CONGE_FIN_AVANT_DEBUT', 'La date de fin précède la date de début.', 'Corriger les dates.');
  for (final c in conges) {
    if (_archive(c) || _t(c['employeId']) != _t(employeId) || c['statutConge'] == 'refuse') continue;
    final x = rh2Jour(c['dateDebut']), y = rh2Jour(c['dateFin']);
    if (x.isEmpty || y.isEmpty) continue;
    if (a.compareTo(y) <= 0 && x.compareTo(b) <= 0) {
      return RefusRh2('CONGE_CHEVAUCHEMENT', 'La période chevauche le congé ${c['reference'] ?? ''} (${_fr(x)} au ${_fr(y)}, ${c['statutConge'] == 'valide' ? 'accordé' : 'en attente'}).',
          'Choisir d’autres dates, ou faire modifier la demande existante.');
    }
  }
  return null;
}

// ---------------------------------------------------------------------------------------------------------------------
// ÉVALUATIONS : campagnes (collection `campagnesEvaluation`).
// ---------------------------------------------------------------------------------------------------------------------

const rh2EtatsCampagne = <Rh2Choix>[Rh2Choix('ouverte', 'Ouverte', 'info'), Rh2Choix('close', 'Close', 'neutral')];

RefusRh2? rh2ControlerCampagne(FicheRh2 c) {
  if (!_vrai(c['libelle'])) return const RefusRh2('CAMPAGNE_LIBELLE_REQUIS', 'L’intitulé de la campagne est obligatoire.', 'Saisir l’intitulé.');
  final a = rh2Jour(c['debut']), b = rh2Jour(c['fin']);
  if (a.isEmpty || b.isEmpty) return const RefusRh2('CAMPAGNE_PERIODE_REQUISE', 'La période évaluée (début et fin) est obligatoire.', 'Saisir la période.');
  if (b.compareTo(a) < 0) return const RefusRh2('CAMPAGNE_FIN_AVANT_DEBUT', 'La fin de la période précède son début.', 'Corriger la période.');
  final l = rh2Jour(c['dateLimite']);
  if (l.isNotEmpty && l.compareTo(a) < 0) return const RefusRh2('CAMPAGNE_LIMITE_INCOHERENTE', 'La date limite précède le début de la période évaluée.', 'Corriger la date limite.');
  return null;
}

/// La population d'une campagne : les agents en poste à la fin de la période, filtrés par service et fonction s'ils sont saisis.
List<FicheRh2> rh2PopulationCampagne(FicheRh2 c, Iterable<FicheRh2> personnel) {
  final fin = rh2Jour(c['fin']);
  return [
    for (final a in rh2AgentsProposables(personnel, date: fin.isEmpty ? '9999-12-31' : fin))
      if ((!_vrai(c['service']) || _t(a['service']) == _t(c['service'])) && (!_vrai(c['fonction']) || _t(a['fonction']) == _t(c['fonction']))) a
  ];
}

/// L'avancement : agents évalués (une évaluation rattachée à la campagne) sur agents attendus.
({int faites, int attendues, List<FicheRh2> restants}) rh2AvancementCampagne(FicheRh2 c, Iterable<FicheRh2> evaluations, Iterable<FicheRh2> personnel) {
  final pop = rh2PopulationCampagne(c, personnel);
  final evalues = {for (final e in evaluations) if (!_archive(e) && _t(e['campagneId']) == _t(c['id'])) _t(e['employeId'])};
  final restants = [for (final a in pop) if (!evalues.contains(_t(a['id']))) a];
  return (faites: pop.length - restants.length, attendues: pop.length, restants: restants);
}

// ---------------------------------------------------------------------------------------------------------------------
// PRESTATAIRES : journal des vacations (collection `vacationsPrestataires`).
// ---------------------------------------------------------------------------------------------------------------------

RefusRh2? rh2ControlerVacationPrestataire(FicheRh2 v) {
  if (!_vrai(v['prestataireId'])) return const RefusRh2('VACATION_PRESTATAIRE_REQUIS', 'La vacation concerne un prestataire.', 'Choisir le prestataire.');
  if (rh2Jour(v['date']).isEmpty) return const RefusRh2('VACATION_DATE_REQUISE', 'La date de la vacation est obligatoire.', 'Saisir la date.');
  final n = _montant(v['actes']);
  if (n == null || n <= 0 || n != n.roundToDouble()) return const RefusRh2('VACATION_ACTES_REQUIS', 'Le nombre d’actes réalisés est un entier positif.', 'Saisir le nombre d’actes.');
  if (!_vrai(v['objet'])) return const RefusRh2('VACATION_OBJET_REQUIS', 'L’objet de la vacation (actes réalisés, service) est obligatoire.', 'Saisir l’objet.');
  return null;
}

/// Les actes d'un prestataire sur un mois « AAAA-MM », tirés du journal des vacations.
int rh2ActesDuMois(Iterable<FicheRh2> vacations, Object? prestataireId, Object? mois) {
  final m = rh2Mois(mois);
  var n = 0;
  for (final v in vacations) {
    if (!_archive(v) && _t(v['prestataireId']) == _t(prestataireId) && rh2Jour(v['date']).startsWith('$m-')) n += (_montant(v['actes']) ?? 0).toInt();
  }
  return n;
}

// ---------------------------------------------------------------------------------------------------------------------
// BADGES : lot imprimé (collection `lotsBadges`), déclaration de perte.
// ---------------------------------------------------------------------------------------------------------------------

/// Le contrôle d'un LOT DE BADGES IMPRIMÉ : au moins un badge, tous en cours (un badge retiré ou perdu ne se réimprime jamais).
RefusRh2? rh2ControlerLotBadges(Iterable<FicheRh2> badges, {required bool Function(Object? etat) actif}) {
  final l = badges.toList();
  if (l.isEmpty) return const RefusRh2('LOT_BADGES_VIDE', 'Le lot ne porte aucun badge.', 'Ajouter des badges à la planche.');
  for (final b in l) {
    if (_archive(b) || !actif(b['etat'])) {
      return RefusRh2('LOT_BADGE_NON_VALIDE', 'Le badge ${b['numero'] ?? ''} n’est plus en cours : réimprimer une carte retirée ou perdue la remettrait en circulation.', 'Retirer ce badge de la planche.');
    }
  }
  return null;
}

/// La déclaration de PERTE d'un badge : motif et date ; le badge passe « perdu / volé », reste au registre, et sera refusé à la vérification.
({RefusRh2? refus, FicheRh2? patch}) rh2DeclarerBadgePerdu(FicheRh2 badge, {required Object? date, required Object? circonstances, required String auteur}) {
  if (badge['etat'] == 'perdu') return (refus: RefusRh2('BADGE_DEJA_PERDU', 'Le badge ${badge['numero']} est déjà déclaré perdu.', 'Rien à faire.'), patch: null);
  if (badge['etat'] == 'retire') return (refus: RefusRh2('BADGE_RETIRE', 'Le badge ${badge['numero']} est déjà retiré.', 'Rien à faire.'), patch: null);
  final d = rh2Jour(date);
  if (d.isEmpty) return (refus: const RefusRh2('BADGE_PERTE_DATE_REQUISE', 'La date de la perte (ou de son constat) est obligatoire.', 'Saisir la date.'), patch: null);
  if (_t(auteur).isEmpty) return (refus: const RefusRh2('BADGE_AUTEUR_REQUIS', 'Aucune action n’est anonyme : la déclaration porte son auteur.', 'Ouvrir une session nominative.'), patch: null);
  return (
    refus: null,
    patch: <String, Object?>{'etat': 'perdu', 'motifRetrait': 'Perte', 'retireLe': d, 'retirePar': _t(auteur), if (_vrai(circonstances)) 'observationRetrait': _t(circonstances)}
  );
}

// ---------------------------------------------------------------------------------------------------------------------
// CONTRAT EN COURS (filtres du personnel et du tableau de bord).
// ---------------------------------------------------------------------------------------------------------------------

/// Le contrat EN COURS d'un agent à [date] (non résilié, commencé, non échu) ; le plus récent si plusieurs. `null` : aucun.
FicheRh2? rh2ContratEnCours(Object? employeId, Iterable<FicheRh2> contrats, {required String date}) {
  FicheRh2? r;
  for (final c in contrats) {
    if (_archive(c) || _t(c['employeId']) != _t(employeId) || c['statutContrat'] == 'resilie') continue;
    final a = rh2Jour(c['dateDebut']), b = rh2Jour(c['dateFin']);
    if (a.isNotEmpty && a.compareTo(date) > 0) continue;
    if (b.isNotEmpty && b.compareTo(date) < 0) continue;
    if (r == null || a.compareTo(rh2Jour(r['dateDebut'])) > 0) r = c;
  }
  return r;
}

/// La valeur du filtre « sans contrat en cours ».
const String rh2SansContrat = 'sans_contrat';

/// Le type du contrat en cours (`nature` du contrat : CDI, CDD…), ou [rh2SansContrat].
String rh2TypeContratEnCours(Object? employeId, Iterable<FicheRh2> contrats, {required String date}) {
  final c = rh2ContratEnCours(employeId, contrats, date: date);
  return c == null || !_vrai(c['nature']) ? rh2SansContrat : _t(c['nature']);
}

// ---------------------------------------------------------------------------------------------------------------------
// COLLECTIONS de ce lot (déclarées au module M10 du magasin ; livraison et synchronisation : voir la note du 06/12/2026).
// ---------------------------------------------------------------------------------------------------------------------

const String rh2ColPublications = 'publicationsPlanning';
const String rh2ColLotsPrimes = 'lotsPrimes';
const String rh2ColPrimesVariables = 'primesVariables';
const String rh2ColCampagnes = 'campagnesEvaluation';
const String rh2ColVacationsPrestataires = 'vacationsPrestataires';
const String rh2ColLotsBadges = 'lotsBadges';
