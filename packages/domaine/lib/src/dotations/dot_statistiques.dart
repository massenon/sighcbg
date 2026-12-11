/// LES STATISTIQUES DES DOTATIONS & ACTION SOCIALE (Direction, 08/12/2026 au soir, écran `pil-stats-dotations` du ruban Pilotage). Fonctions PURES, calculées à partir des
/// règles de `dot_regles.dart` : aucun solde n'est recopié (le solde est celui de [dotSolde], l'état celui de [dotStatutEnveloppe]), aucun nom de patient n'entre dans un
/// agrégat (les patients aidés se COMPTENT par dossier). « Non calculable » n'est jamais zéro : un montant qu'une pièce manquante empêche de calculer est `null`.
library;

import 'dot_regles.dart';

String _t(Object? v) => '${v ?? ''}'.trim();
double _n(Object? v) => v is num ? v.toDouble() : (double.tryParse(_t(v).replaceAll(RegExp(r'[\s  ]'), '').replaceAll(',', '.')) ?? 0);
String _jour(Object? v) {
  final s = _t(v);
  return s.length >= 10 ? s.substring(0, 10) : s;
}

bool _dansPeriode(String jour, String du, String au) => (du.isEmpty || jour.compareTo(du) >= 0) && (au.isEmpty || jour.compareTo(au) <= 0);

/// Le motif d'une consommation qu'aucune prise en charge ni campagne ne justifie : il est DIT, jamais rangé ailleurs.
const String dotMotifNonRenseigne = 'non_renseigne';

/// Le service d'une consommation dont la pièce est introuvable : dit, jamais deviné.
const String dotServiceNonAttribue = 'non_attribue';

/// Une ligne d'agrégat : sa clé, son libellé, le montant consommé et le nombre de dossiers aidés (jamais de nom).
class DotAgregat {
  const DotAgregat(this.cle, this.libelle, this.montant, this.patients);
  final String cle;
  final String libelle;
  final double montant;
  final int patients;

  Map<String, Object?> versJson() => {'cle': cle, 'libelle': libelle, 'montant': montant, 'patients': patients};
}

/// Une enveloppe proche de l'épuisement ou de l'expiration.
class DotAlerteEnveloppe {
  const DotAlerteEnveloppe({required this.enveloppeId, required this.libelle, required this.raison, required this.solde, required this.tauxRestant, this.joursRestants});
  final String enveloppeId;
  final String libelle;

  /// `epuisement` ou `expiration`.
  final String raison;
  final double solde;

  /// Le solde en % du montant alloué (0 à 100).
  final double tauxRestant;
  final int? joursRestants;

  Map<String, Object?> versJson() =>
      {'enveloppeId': enveloppeId, 'raison': raison, 'solde': solde, 'tauxRestant': tauxRestant, if (joursRestants != null) 'joursRestants': joursRestants};
}

/// Le coût des soins et des médicaments offerts sur la période.
class DotCoutsOfferts {
  const DotCoutsOfferts(
      {required this.coutClinique, required this.partDotation, required this.partAssureur, required this.partPatient, required this.medicamentsQuantite, required this.medicamentsValeur});

  /// Le coût clinique des soins réglés par une dotation (total des pièces concernées) ; `null` : une pièce est introuvable, non calculable.
  final double? coutClinique;
  final double partDotation;
  final double? partAssureur;

  /// Ce qui reste à la charge du patient sur ces pièces ; `null` : non calculable.
  final double? partPatient;
  final double medicamentsQuantite;

  /// La valeur ESTIMÉE des médicaments donnés remis (mention du lot) ; `null` dès qu'une sortie n'a pas de valeur estimée.
  final double? medicamentsValeur;

  Map<String, Object?> versJson() => {
        'coutClinique': coutClinique,
        'partDotation': partDotation,
        'partAssureur': partAssureur,
        'partPatient': partPatient,
        'medicamentsQuantite': medicamentsQuantite,
        'medicamentsValeur': medicamentsValeur,
      };
}

/// Le résultat des statistiques : quatre indicateurs, quatre agrégats, les coûts offerts, les alertes.
class DotStatistiques {
  const DotStatistiques(
      {required this.fondsRecus,
      required this.consomme,
      required this.soldeDisponible,
      required this.patientsAides,
      required this.parFonds,
      required this.parDonateur,
      required this.parService,
      required this.parMotif,
      required this.couts,
      required this.alertes});

  /// Les fonds reçus sur la période (enveloppes financières VALIDÉES, date de réception dans la période).
  final double fondsRecus;

  /// Le montant consommé sur la période (versements « Dotation » en vigueur).
  final double consomme;

  /// Le solde disponible au jour (enveloppes actives : [dotSolde], jamais recopié).
  final double soldeDisponible;

  /// Les dossiers patients aidés sur la période (versements et médicaments remis), comptés sans nom.
  final int patientsAides;
  final List<DotAgregat> parFonds, parDonateur, parService, parMotif;
  final DotCoutsOfferts couts;
  final List<DotAlerteEnveloppe> alertes;
}

/// Le libellé d'une enveloppe : son libellé, à défaut son numéro.
String _libelleEnveloppe(DotFiche e) => _t(e['libelle']).isNotEmpty ? _t(e['libelle']) : _t(e['numero']);

/// LES STATISTIQUES sur une période [du]–[au] (`AAAA-MM-JJ`, vides : sans borne), au [jour] (pour le solde et les alertes). Filtres : [fonds] (identifiant d'enveloppe), [donateur]
/// (identifiant), [service] (secteur de recette, ou [dotServiceNonAttribue]), [motif] (motif de prise en charge, `campagne`, ou [dotMotifNonRenseigne]).
/// [seuilEpuisementPct] : une enveloppe active dont le solde est au plus ce % de son montant est signalée ; [joursAvantExpiration] : une enveloppe qui expire dans ce délai l'est aussi.
DotStatistiques dotStatistiques({
  Iterable<DotFiche> enveloppes = const [],
  Iterable<DotFiche> donateurs = const [],
  Iterable<DotFiche> versements = const [],
  Iterable<DotFiche> factures = const [],
  Iterable<DotFiche> pecs = const [],
  Iterable<DotFiche> campagnes = const [],
  Iterable<DotFiche> mouvements = const [],
  String du = '',
  String au = '',
  required String jour,
  String fonds = '',
  String donateur = '',
  String service = '',
  String motif = '',
  // Les seuils sont lus en base par l'appelant (`dotations.alerteEpuisementPct`, `dotations.alerteExpirationJours`) : aucune valeur écrite ici.
  required num seuilEpuisementPct,
  required int joursAvantExpiration,
}) {
  final envs = [
    for (final e in enveloppes)
      if (e['statut'] != 'archive' && (fonds.isEmpty || '${e['id']}' == fonds) && (donateur.isEmpty || '${e['donateurId']}' == donateur)) e
  ];
  final facs = {for (final f in factures) '${f['id']}': f};
  final nomsDonateurs = {for (final d in donateurs) '${d['id']}': _t(d['nom'])};

  // Chaque versement se RÉPARTIT par service, au prorata des lignes qu'il règle (toutes les lignes de sa pièce s'il n'en nomme aucune).
  final parts = <({DotFiche env, DotFiche v, String service, String motif, double montant})>[];
  for (final e in envs) {
    for (final v in dotVersementsEnveloppe(e, versements)) {
      if (!_dansPeriode(_jour(v['date']), du, au)) continue;
      final f = facs['${v['factureId']}'];
      final pec = dotPecApprouveeDe(v['patientId'] ?? f?['patientId'], e['id'], pecs);
      final m = pec != null ? _t(pec['motif']) : (dotCampagneOuverte(e['id'], campagnes, _jour(v['date'])) != null ? dotMotifCampagne : dotMotifNonRenseigne);
      final montant = _n(v['montant']);
      final nommees = [for (final x in (v['lignes'] as List? ?? const [])) '$x'];
      final lignes = f == null
          ? const <Map>[]
          : [for (final l in (f['lignes'] as List? ?? const [])) if (l is Map && (nommees.isEmpty || nommees.contains('${l['id']}'))) l];
      final poids = <String, double>{};
      for (final l in lignes) {
        final s = dotSecteurLigne(l.cast<String, Object?>());
        poids[s] = (poids[s] ?? 0) + _n(l['montant']);
      }
      final total = poids.values.fold(0.0, (a, x) => a + x);
      if (total <= 0) {
        parts.add((env: e, v: v, service: dotServiceNonAttribue, motif: m, montant: montant));
      } else {
        for (final p in poids.entries) {
          parts.add((env: e, v: v, service: p.key, motif: m, montant: montant * p.value / total));
        }
      }
    }
  }
  final retenues = [for (final p in parts) if ((service.isEmpty || p.service == service) && (motif.isEmpty || p.motif == motif)) p];

  String dossier(DotFiche v) => _t(v['patientId']).isNotEmpty ? _t(v['patientId']) : _t(v['patientCode']);
  List<DotAgregat> agreger(String Function(({DotFiche env, DotFiche v, String service, String motif, double montant})) cle, String Function(String) libelle) {
    final montants = <String, double>{};
    final dossiers = <String, Set<String>>{};
    for (final p in retenues) {
      final k = cle(p);
      montants[k] = (montants[k] ?? 0) + p.montant;
      final d = dossier(p.v);
      if (d.isNotEmpty) dossiers.putIfAbsent(k, () => {}).add(d);
    }
    final out = [for (final k in montants.keys) DotAgregat(k, libelle(k), _arrondi(montants[k]!), dossiers[k]?.length ?? 0)];
    out.sort((a, b) => b.montant != a.montant ? b.montant.compareTo(a.montant) : a.libelle.compareTo(b.libelle));
    return out;
  }

  final libellesEnv = {for (final e in envs) '${e['id']}': _libelleEnveloppe(e)};
  final parFonds = agreger((p) => '${p.env['id']}', (k) => libellesEnv[k] ?? k);
  final parDonateur = agreger((p) => _t(p.env['donateurId']).isEmpty ? '' : '${p.env['donateurId']}',
      (k) => k.isEmpty ? 'Donateur non renseigné' : (nomsDonateurs[k]?.isNotEmpty == true ? nomsDonateurs[k]! : k));
  final parService = agreger((p) => p.service, (k) => k == dotServiceNonAttribue ? 'Service non attribué (pièce introuvable)' : (dotSecteurs.where((s) => s.$1 == k).firstOrNull?.$2 ?? k));
  final parMotif = agreger((p) => p.motif, (k) => k == dotMotifNonRenseigne ? 'Motif non renseigné' : dotLibelle(dotMotifs, k));

  // Les médicaments donnés remis (circuit social), sur la période et les mêmes fonds ; un filtre de service ou de motif ne les connaît pas : ils sont alors écartés.
  final idsEnv = {for (final e in envs) '${e['id']}'};
  final sorties = [
    for (final mv in mouvements)
      if (mv['circuit'] == 'don_social' && mv['statut'] != 'archive' && idsEnv.contains('${mv['enveloppeId']}') && _dansPeriode(_jour(mv['date']), du, au) && service.isEmpty && motif.isEmpty) mv
  ];

  // Les coûts : sur les pièces que la période a réglées par une dotation.
  final piecesIds = {for (final p in retenues) '${p.v['factureId'] ?? ''}'};
  final introuvable = piecesIds.any((id) => id.isEmpty || !facs.containsKey(id));
  final pieces = [for (final id in piecesIds) if (facs.containsKey(id)) facs[id]!];
  final partDotation = _arrondi(retenues.fold(0.0, (a, p) => a + p.montant));
  final filtreLignes = service.isNotEmpty || motif.isNotEmpty;
  final cout = introuvable || filtreLignes ? null : pieces.fold(0.0, (a, f) => a + _n(f['montantTTC'] ?? _sommeLignes(f)));
  final assureur = introuvable || filtreLignes ? null : pieces.fold(0.0, (a, f) => a + _n(f['partAssurance']));
  final valeurs = [for (final mv in sorties) mv['valeurEstimee']];
  final couts = DotCoutsOfferts(
    coutClinique: cout == null ? null : _arrondi(cout),
    partDotation: partDotation,
    partAssureur: assureur == null ? null : _arrondi(assureur),
    partPatient: cout == null || assureur == null ? null : _arrondi(cout - assureur - partDotation),
    medicamentsQuantite: sorties.fold(0.0, (a, mv) => a + _n(mv['quantite'])),
    medicamentsValeur: valeurs.any((x) => x == null || _t(x).isEmpty) ? null : _arrondi(valeurs.fold(0.0, (a, x) => a + _n(x))),
  );

  // Les indicateurs.
  final fondsRecus = envs
      .where((e) => e['type'] == dotTypeFinanciere && e['validee'] == true && _dansPeriode(_jour(e['dateReception'] ?? e['dateValidation']), du, au))
      .fold(0.0, (a, e) => a + _n(e['montant']));
  final actives = [for (final e in envs) if (e['type'] == dotTypeFinanciere && dotStatutEnveloppe(e, versements: versements, jour: jour) == dotEnvActive) e];
  final solde = actives.fold(0.0, (a, e) => a + dotSolde(e, versements));
  final aides = <String>{
    for (final p in retenues)
      if (dossier(p.v).isNotEmpty) dossier(p.v),
    for (final mv in sorties)
      if (_t(mv['patientId'] ?? mv['patientCode']).isNotEmpty) _t(mv['patientId'] ?? mv['patientCode']),
  };

  // Les alertes : enveloppes actives proches de l'épuisement (solde au plus [seuilEpuisementPct] % du montant) ou de l'expiration (dans [joursAvantExpiration] jours).
  final alertes = <DotAlerteEnveloppe>[];
  final j = DateTime.tryParse(_jour(jour));
  for (final e in actives) {
    final montant = _n(e['montant']);
    final s = dotSolde(e, versements);
    final reste = montant > 0 ? _arrondi(s * 100 / montant) : 0.0;
    if (montant > 0 && reste <= seuilEpuisementPct) {
      alertes.add(DotAlerteEnveloppe(enveloppeId: '${e['id']}', libelle: _libelleEnveloppe(e), raison: 'epuisement', solde: _arrondi(s), tauxRestant: reste));
    }
    final exp = DateTime.tryParse(_jour(e['dateExpiration']));
    if (j != null && exp != null) {
      final jours = exp.difference(j).inDays;
      if (jours >= 0 && jours <= joursAvantExpiration) {
        alertes.add(DotAlerteEnveloppe(
            enveloppeId: '${e['id']}', libelle: _libelleEnveloppe(e), raison: 'expiration', solde: _arrondi(s), tauxRestant: reste, joursRestants: jours));
      }
    }
  }

  return DotStatistiques(
    fondsRecus: _arrondi(fondsRecus),
    consomme: partDotation,
    soldeDisponible: _arrondi(solde),
    patientsAides: aides.length,
    parFonds: parFonds,
    parDonateur: parDonateur,
    parService: parService,
    parMotif: parMotif,
    couts: couts,
    alertes: alertes,
  );
}

double _sommeLignes(DotFiche f) => [for (final l in (f['lignes'] as List? ?? const [])) if (l is Map) _n(l['montant'])].fold(0.0, (a, x) => a + x);

/// Arrondi au centime (les prorata par service ne laissent jamais de fraction parasite).
double _arrondi(double v) => (v * 100).roundToDouble() / 100;
