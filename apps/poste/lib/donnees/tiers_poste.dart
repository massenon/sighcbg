import 'package:flutter/foundation.dart';
import 'package:sigh_domaine/sigh_domaine.dart' as d;

import '../core/service_installation.dart';
import 'gestes_magasin.dart';
import 'magasin.dart';
import 'mecef_poste.dart';
import 'parametres_aib.dart';
import 'service_droits.dart';

/// LA FACTURE À UN TIERS AU POSTE (Direction de Baguidi, BE 1 à BE 12, 23/11/2026) : la colle entre les fonctions pures de `comptabilite/tiers_payeurs.dart` et le magasin. Les REFUS sont ceux du
/// domaine (nommés : code, motif, geste) ; ici on assemble les fiches, on écrit ce que le domaine autorise, on passe les écritures comptables et on journalise (RG-12). Un refus n'écrit RIEN.
///
/// Une seule collection de pièces (`facturesTiers`, les deux circuits), UNE seule d'avoirs (`avoirs`, BE 12) ; la pièce émise ne se réécrit jamais (garde du magasin, [gardeFactureTiersLignes]).
class TiersPoste {
  TiersPoste(this.m, {required this.role, DateTime Function()? horloge, String? auteur, d.DroitsGestes? gestes})
      : _horloge = horloge ?? DateTime.now,
        _auteur = auteur,
        _gestesInjectes = gestes;
  final Magasin m;
  final String role;
  final DateTime Function() _horloge;
  final String? _auteur;
  final d.DroitsGestes? _gestesInjectes;

  String get auteur => _auteur ?? m.utilisateur;
  String get aujourdhui => d.parametreDateIso(_horloge());
  /// Les gestes EN FORCE : ceux de l'écran (matrice, module fermé) quand l'appelant les donne, sinon ceux des fiches du magasin.
  d.DroitsGestes get _gestes => _gestesInjectes ?? gestesDuMagasin(m);

  CollectionMagasin get colTiers => m.collection(d.colTiersPayeurs);
  CollectionMagasin get colFactures => m.collection(d.colFacturesTiers);
  CollectionMagasin get colAvoirs => m.collection('avoirs');
  CollectionMagasin get colReglements => m.collection(d.colReglementsTiers);
  CollectionMagasin get colLettrages => m.collection(d.colLettragesTiers);

  bool get peutEmettre => role.isNotEmpty && _gestes.peut(role, d.gesteEmettreFactureTiers);
  bool get peutCorriger => role.isNotEmpty && _gestes.peut(role, d.gesteCorrigerFactureTiers);
  bool get peutDeciderAib => role.isNotEmpty && _gestes.peut(role, d.gesteAibTenir);

  /// Ce poste est-il un FILEUL rattaché à une mère ?
  bool get rattache => ServiceDroits.de(m).estFileul;

  /// Ce poste n'attribue-t-il QUE des rangs PROVISOIRES ? Un fileul, rattaché OU PAS ENCORE (Direction, 23/11/2026) : le rang définitif n'est donné que par la mère, au rattachement
  /// et à la synchronisation. Seuls la mère et le poste autonome (qui n'est pas un fileul) tiennent la numérotation définitive.
  bool get rangProvisoireSeulement => rattache || ServiceInstallation.de(m).modeFileul;

  List<Map<String, Object?>> get _parametres => m.collection(d.parCollectionParametres).actives;

  /// Le mode du montant dû en vigueur à [date] (réglage de clinique `tiers.modeMontantDu`).
  String modeMontantDu([String? date]) => d.tiersModeMontantDuA(_parametres, date ?? aujourdhui);

  /// Les bornes de la balance âgée des tiers en vigueur à [date] (réglage de clinique).
  d.AssBornes bornes([String? date]) => d.bornesBalanceAgeeTiersA(_parametres, date ?? aujourdhui);

  Map<String, Object?> _refus(d.RefusTiersPayeur r) => r.toJson();

  Map<String, Object?> _non(String code, String motif, String geste) => {'ok': false, 'code': code, 'motif': motif, 'geste': geste};

  // --- Les tiers ---------------------------------------------------------------------------------------------------------------------------
  List<Map<String, Object?>> versions(String code) => colTiers.actives.where((v) => v['code'] == code).toList()..sort((a, b) => '${a['dateEffet']}'.compareTo('${b['dateEffet']}'));
  Map<String, Object?>? aLaDate(String code, String date) => d.tiersALaDate(colTiers.actives, code, date);
  List<String> codes() => ({for (final v in colTiers.toutes) '${v['code']}'}.toList()..sort());

  String? _t(Object? v) => v == null || '$v'.trim().isEmpty ? null : '$v'.trim();

  Map<String, Object?>? _refusDroitEmettre(String quoi, String code) => peutEmettre
      ? null
      : _non(code, '$quoi est un geste réservé (« ${d.gesteEmettreFactureTiers} ») que votre rôle ne détient pas.', 'Demander ce geste à un rôle qui le détient (matrice des gestes réservés).');

  Map<String, Object?>? _refusDroitCorriger(String quoi, String code) => peutCorriger
      ? null
      : _non(code, '$quoi est un geste réservé (« ${d.gesteCorrigerFactureTiers} ») que votre rôle ne détient pas.', 'Demander ce geste à un rôle qui le détient (matrice des gestes réservés).');

  Map<String, Object?>? _exerciceClos(String date) {
    final clos = d.cfbControleDateEffet(date, exercices: m.collection('exercices').toutes, aujourdhui: _horloge());
    return clos == null ? null : _non(clos.code, clos.motif, '${clos.geste ?? ''}');
  }

  Map<String, Object?> creerTiers(Map<String, Object?> o) {
    final r = _refusDroitEmettre('Tenir la fiche d’un tiers payeur', 'TIERS_RESERVE');
    if (r != null) return r;
    final l = d.tiersLireChamps(o, longueurIfu: _longueurIfu());
    if (!l.ok) return _refus(l.refus!);
    final dateEffet = '${o['dateEffet'] ?? ''}'.isEmpty ? aujourdhui : '${o['dateEffet']}'.substring(0, 10);
    final clos = _exerciceClos(dateEffet);
    if (clos != null) return clos;
    final champs = l.donnees!;
    if (champs['ifu'] != null) {
      for (final v in colTiers.actives) {
        if (v['ifu'] == champs['ifu']) {
          return _non('TIERS_IFU_DEJA_PRIS', 'L’IFU ${champs['ifu']} est déjà porté par le tiers payeur ${v['code']} (${v['nom']}).', 'Ouvrir la fiche de ${v['code']} et y poser une nouvelle version datée.');
        }
      }
    }
    final code = d.numeroSuivant(d.serieTiersPayeurs, existants: [for (final v in colTiers.toutes) {'code': v['code']}], champ: 'code');
    final fiche = {
      'code': code,
      'version': 1,
      'dateEffet': dateEffet,
      'dateFin': null,
      ...champs,
      'assureurCode': _t(o['assureurCode']),
      'adresse': _t(o['adresse']),
      'contact': _t(o['contact']),
      'conditions': _t(o['conditions']),
      'creePar': auteur,
      'creeLe': _horloge().toIso8601String(),
    };
    final ins = colTiers.inserer(fiche, prefixe: 'TPY');
    m.journaliser('Tiers payeur : création', 'M9', 'tiersPayeurs', '${ins.fiche['id']}', null, {'code': code, 'nom': champs['nom'], 'ifu': champs['ifu'], 'type': champs['type'], 'dateEffet': dateEffet});
    return {'ok': true, 'id': ins.fiche['id'], 'code': code, 'fiche': ins.fiche};
  }

  int _longueurIfu() => parametresAib(m, _horloge()).longueurIfu;

  Map<String, Object?> nouvelleVersion(String code, Map<String, Object?> o) {
    final r = _refusDroitEmettre('Tenir la fiche d’un tiers payeur', 'TIERS_RESERVE');
    if (r != null) return r;
    final vs = versions(code);
    if (vs.isEmpty) return _non('TIERS_INCONNU', 'Le tiers payeur « $code » n’existe pas.', 'Choisir un tiers de la liste.');
    final der = vs.last;
    final motif = '${o['motif'] ?? ''}'.trim();
    if (motif.isEmpty) return _non('TIERS_MOTIF_ABSENT', 'Un motif est obligatoire pour poser une nouvelle version de la fiche d’un tiers payeur.', 'Dire ce qui change et pourquoi.');
    final dateEffet = '${o['dateEffet'] ?? ''}'.isEmpty ? aujourdhui : '${o['dateEffet']}'.substring(0, 10);
    final clos = _exerciceClos(dateEffet);
    if (clos != null) return clos;
    if (dateEffet.compareTo('${der['dateEffet']}') <= 0) {
      return _non('TIERS_DATE_ANTERIEURE', 'La date d’effet ($dateEffet) n’est pas postérieure à celle de la version en cours (${der['dateEffet']}) : une version ne se réécrit pas.', 'Choisir une date d’effet postérieure.');
    }
    final l = d.tiersLireChamps({...der, ...o}, longueurIfu: _longueurIfu());
    if (!l.ok) return _refus(l.refus!);
    final champs = l.donnees!;
    if (champs['ifu'] != null) {
      for (final v in colTiers.actives) {
        if (v['ifu'] == champs['ifu'] && v['code'] != code) {
          return _non('TIERS_IFU_DEJA_PRIS', 'L’IFU ${champs['ifu']} est déjà porté par le tiers payeur ${v['code']} (${v['nom']}).', 'Un IFU n’appartient qu’à un tiers payeur.');
        }
      }
    }
    final fiche = {
      'code': code,
      'version': ((der['version'] as num?) ?? 1) + 1,
      'dateEffet': dateEffet,
      'dateFin': null,
      'motif': motif,
      ...champs,
      'assureurCode': _t(o.containsKey('assureurCode') ? o['assureurCode'] : der['assureurCode']),
      'adresse': _t(o.containsKey('adresse') ? o['adresse'] : der['adresse']),
      'contact': _t(o.containsKey('contact') ? o['contact'] : der['contact']),
      'conditions': _t(o.containsKey('conditions') ? o['conditions'] : der['conditions']),
      'creePar': auteur,
      'creeLe': _horloge().toIso8601String(),
    };
    final veille = DateTime.parse('${dateEffet}T00:00:00Z').subtract(const Duration(days: 1)).toIso8601String().substring(0, 10);
    if (der['dateFin'] == null || '${der['dateFin']}'.compareTo(dateEffet) >= 0) colTiers.mettreAJour(der['id'], {'dateFin': veille}, journaliser: false);
    final ins = colTiers.inserer(fiche, prefixe: 'TPY');
    m.journaliser('Tiers payeur : nouvelle version', 'M9', 'tiersPayeurs', '${ins.fiche['id']}', {'version': der['version'], 'nom': der['nom'], 'ifu': der['ifu']},
        {'code': code, 'version': fiche['version'], 'nom': fiche['nom'], 'ifu': fiche['ifu'], 'dateEffet': dateEffet, 'motif': motif});
    return {'ok': true, 'id': ins.fiche['id'], 'code': code, 'version': fiche['version'], 'fiche': ins.fiche};
  }

  /// Le tiers de type assureur d'une compagnie ou d'un IFU (CONVERGENCE avec M9, BE 9) : la fiche en vigueur qui porte cet IFU, sinon une fiche créée au vol (type `assureur`, rattachée à
  /// la compagnie). Le geste de la facture mère l'autorise (le comptable qui émet la pièce du relevé tient aussi sa fiche). `null` sans IFU lisible.
  Map<String, Object?>? tiersAssureurPour({required String ifu, required String nom, String? assureurCode}) {
    final i = ifu.replaceAll(RegExp('[\\s  ]'), '');
    if (i.isEmpty) return null;
    for (final v in colTiers.actives) {
      if (v['ifu'] == i && v['dateFin'] == null) return v;
    }
    final r = creerTiers({'nom': nom, 'ifu': i, 'type': 'assureur', 'assureurCode': assureurCode});
    return r['ok'] == true ? (r['fiche'] as Map).cast<String, Object?>() : null;
  }

  // --- Les pièces --------------------------------------------------------------------------------------------------------------------------
  Map<String, Object?>? facturePatient(Object? id) => m.collection('factures').parId(id);

  /// Les lignes d'une facture patient avec ce qui reste facturable à un tiers (lecture seule, pour l'écran et la caisse).
  d.VerdictTiers lignesFacturables(Object? factureId, {Object? saufId}) => d.tiersLignesFacturables(facturePatient(factureId), colFactures.actives, saufId: saufId);

  /// PROPOSER la facture (brouillon, aucun numéro, aucune décision d'AIB) : `{tiersCode, date?, note?, lignes: [{factureId, ligneId, montant}]}`.
  Map<String, Object?> proposer(Map<String, Object?> o) {
    final date = '${o['date'] ?? ''}'.isEmpty ? aujourdhui : '${o['date']}'.substring(0, 10);
    final clos = RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(date) ? _exerciceClos(date) : null;
    if (clos != null && peutEmettre) return clos;
    final v = d.tiersProposer(
        role: role,
        gestes: _gestes,
        tiersCode: '${o['tiersCode'] ?? ''}',
        date: date,
        tiersVersions: colTiers.actives,
        demandees: (o['lignes'] as List? ?? const []).map((x) => (x as Map).cast<String, Object?>()).toList(),
        facturePatient: facturePatient,
        piecesTiers: colFactures.actives,
        facturesMere: m.collection('facturesMere').actives,
        auteur: auteur,
        instant: _horloge().toIso8601String(),
        longueurIfu: _longueurIfu(),
        note: o['note'] == null ? null : '${o['note']}');
    if (!v.ok) return _refus(v.refus!);
    final ins = colFactures.inserer({...v.donnees!, 'ecritureStatut': 'a_passer'}, prefixe: 'FTP');
    final f = ins.fiche;
    m.journaliser('Facture à un tiers : brouillon proposé', 'M9', 'FactureTiers', '${f['id']}', null,
        {'tiersCode': f['tiersCode'], 'ifu': f['acheteurIfu'], 'base': f['base'], 'lignes': (f['lignes'] as List).length, 'patients': (f['patients'] as List).length, 'date': date});
    return {'ok': true, 'id': f['id'], 'fiche': f};
  }

  /// La DÉCISION de l'AIB (geste `aib_tenir`, jamais le caissier) : le domaine décide du refus ou rend la décision signée ; ici on l'écrit sur le brouillon.
  Map<String, Object?> deciderAib(Object? id, Map<String, Object?> saisie) {
    final f = colFactures.parId(id);
    if (f == null || f['statut'] == 'archive') return _non('FACTURE_TIERS_INTROUVABLE', 'La facture à un tiers « $id » n’existe pas.', 'Choisir une pièce de la liste.');
    final r = d.tiersDeciderAib(
        role: role,
        gestes: _gestes,
        facture: f,
        saisie: saisie,
        acteur: auteur,
        instant: _horloge().toIso8601String(),
        situations: m.collection('situationsAib').actives,
        versions: m.collection('baremeAib').actives,
        parametres: parametresAib(m, _horloge()));
    if (!r.ok) return _refus(r.refus!);
    final dec = (r.donnees!['decision'] as Map).cast<String, Object?>();
    colFactures.mettreAJour(id, {'aibDecision': dec}, journaliser: false);
    m.journaliser('Facture à un tiers : décision de l’AIB', 'M9', 'FactureTiers', '$id', {'aibDecision': f['aibDecision'] == null ? null : (f['aibDecision'] as Map)['appliquer']},
        {'appliquer': dec['appliquer'], 'taux': dec['taux'], if (dec['mode'] != null) 'mode': dec['mode'], 'motif': dec['motif']});
    return {'ok': true, 'id': id, 'decision': dec};
  }

  /// ÉMETTRE : geste, décision de l'AIB, acheteur, lignes encore facturables, exercice ouvert, montants au mode du réglage, numéro (provisoire sur un fileul rattaché, définitif ailleurs),
  /// écriture comptable équilibrée (RG-10 ; aucune écriture d'AIB subi, D4), puis certification (le poste ne fabrique jamais un numéro MECeF).
  Map<String, Object?> emettre(Object? id) {
    final f = colFactures.parId(id);
    if (f == null || f['statut'] == 'archive') {
      final r = _refusDroitEmettre('Émettre une facture à un tiers payeur', 'FACTURE_TIERS_RESERVEE');
      return r ?? _non('FACTURE_TIERS_INTROUVABLE', 'La facture à un tiers « $id » n’existe pas.', 'Choisir une pièce de la liste.');
    }
    final ctrl = d.tiersControleEmission(role: role, gestes: _gestes, facture: f);
    if (ctrl != null) return _refus(ctrl.refus!);
    final clos = _exerciceClos('${f['date']}');
    if (clos != null) return clos;
    for (final l0 in (f['lignes'] as List)) {
      final l = (l0 as Map).cast<String, Object?>();
      final lf = d.tiersLignesFacturables(facturePatient(l['factureId']), colFactures.actives, saufId: f['id']);
      if (!lf.ok) return _refus(lf.refus!);
      final lg = [for (final x in (lf.donnees!['lignes'] as List).cast<Map<String, Object?>>()) if (x['ligneId'] == l['ligneId']) x].firstOrNull;
      if (lg == null || lg['disponible'] == null || (l['montant'] as num) > (lg['disponible'] as num)) {
        return _non('FACTURE_TIERS_MONTANT_DEPASSE', 'La ligne « ${l['designation']} » n’a plus le montant facturable demandé : une autre pièce l’a prise ou le patient l’a encaissée.', 'Reprendre le brouillon.');
      }
    }
    final mode = modeMontantDu('${f['date']}');
    final mm = d.tiersMontantsEmission(f, mode: mode);
    if (!mm.ok) return _refus(mm.refus!);
    final autres = colFactures.toutes;
    final numero = rangProvisoireSeulement
        ? d.tiersNumeroFactureProvisoire(date: f['date'], poste: m.etiquettePoste, pieces: autres)
        : d.tiersNumeroFactureDefinitif(date: f['date'], pieces: autres);
    final patch = <String, Object?>{
      ...mm.donnees!,
      'statut': d.statutFactureTiersEmise,
      'numero': numero,
      'emisPar': auteur,
      'emisLe': _horloge().toIso8601String(),
    };
    final maintenant = _horloge();
    final mecefActif = d.fermeturesEnVigueur(m.collection('modulesActifs').toutes).mecefEnService;
    String? motifMecef;
    if (!mecefActif) {
      patch.addAll({'statutMecef': null, 'baseMecef': null});
    } else {
      final ad = adaptateurDuPoste(m, maintenant);
      if (!ad.configure) {
        final refus = ad.refus!;
        final modele = ad is d.AdaptateurNonConfigure ? ad.modeleBoitier : null;
        patch.addAll({...d.champsEnAttenteCertification(refus, ad.mode), ...d.champsAppareilMecef(ad.mode, modele)});
        motifMecef = refus.motif;
      } else {
        patch.addAll({'statutMecef': 'en_attente', 'codeRetour': 'MECEF_EMISSION_ASYNCHRONE'});
      }
    }
    final annule = colFactures.mettreAJour(id, patch, journaliser: false);
    final ecr = passerEcritures({...f, ...patch}, id);
    if (ecr.refus != null) {
      annule();
      return ecr.refus!;
    }
    colFactures.mettreAJour(id, ecr.champs, journaliser: false);
    final reduite = reduirePartPatient({...f, ...patch});

    m.journaliser('Facture à un tiers : émission', 'M9', 'FactureTiers', numero, {'statut': 'brouillon'},
        {'statut': 'émise', 'tiers': f['tiersCode'], 'ifu': f['acheteurIfu'], 'base': patch['baseMecef'] ?? f['base'], 'aibTaux': patch['aibTaux'], 'aib': patch['aibMontant'], 'dû': patch['montantDu'], 'mode': mode, 'écriture': ecr.champs['ecritureStatut']});
    return {'ok': true, 'id': id, 'numero': numero, 'montantDu': patch['montantDu'], 'aib': patch['aibMontant'], 'provisoire': d.tiersNumeroProvisoire(numero), 'facturesPatientReduites': reduite, 'ecritureStatut': ecr.champs['ecritureStatut'], 'ecritureMotif': ecr.champs['ecritureMotif'], 'motifMecef': motifMecef};
  }

  /// Passe l'écriture de la pièce émise ; rend les champs à porter (`ecritureStatut`, `ecritureIds`) ou un refus nommé (exercice clos : tout est défait).
  ({Map<String, Object?> champs, Map<String, Object?>? refus}) passerEcritures(Map<String, Object?> f, Object? id) {
    final comptes = comptesAib(m, _horloge());
    final e = d.ecrituresFactureTiers(f, comptes: comptes);
    if (!e.passee) {
      return (champs: {'ecritureStatut': 'non_passee', 'ecritureMotif': e.motif, 'ecritureRaison': e.nonPassee}, refus: null);
    }
    // RG-10 (Direction, 06/12/2026) : contrôle commun d'équilibre avant toute écriture.
    final desequilibre = d.cpaRefusEquilibreAuto(e.ecritures, origine: 'Écriture de la facture à un tiers');
    if (desequilibre != null) return (champs: const {}, refus: _non(desequilibre.code, desequilibre.motif, desequilibre.geste));
    final ecr = m.collection('ecritures');
    final ids = <String>[];
    final annul = <VoidCallback>[];
    try {
      for (final x in e.ecritures) {
        final w = ecr.inserer({...x, 'statut': 'brouillon'}, prefixe: 'ECR');
        ids.add('${w.fiche['id']}');
        annul.add(w.annuler);
      }
    } on EcritureRefusee catch (x) {
      for (final u in annul.reversed) {
        u();
      }
      return (champs: const {}, refus: _non('ECRITURE_REFUSEE', x.motif, 'Corriger la période comptable (exercice clos) ou passer l’écriture par la clôture, puis réémettre.'));
    }
    return (champs: {'ecritureStatut': 'passee', 'ecritureIds': ids}, refus: null);
  }

  /// BE 11 : la pièce émise REDUIT la part du patient sur les lignes qu'elle prend en charge (`partTiers` en plus, `partPatient` en moins, ligne par ligne et sur la facture) : la caisse n'encaisse
  /// ensuite que ce que le patient doit. La facture du patient n'est pas encore normalisée (le domaine refuse sinon) ; rien d'autre n'y change (la part de l'assureur reste intacte).
  /// Rend le nombre de factures de patients touchées.
  int reduirePartPatient(Map<String, Object?> piece, {bool restituer = false}) {
    final par = <Object?, List<Map<String, Object?>>>{};
    for (final l0 in (piece['lignes'] as List? ?? const [])) {
      final l = (l0 as Map).cast<String, Object?>();
      (par[l['factureId']] ??= []).add(l);
    }
    var n = 0;
    for (final e in par.entries) {
      final fac = m.collection('factures').parId(e.key);
      if (fac == null) continue;
      var delta = 0;
      final lignes = [
        for (final l0 in (fac['lignes'] as List? ?? const []))
          () {
            final l = {...(l0 as Map).cast<String, Object?>()};
            final prises = e.value.where((x) => x['ligneId'] == l['id']);
            if (prises.isEmpty) return l;
            final mt = prises.fold<int>(0, (a, x) => a + (x['montant'] as num).toInt());
            final tiers = ((l['partTiers'] as num?) ?? 0).toInt() + (restituer ? -mt : mt);
            final partPat = ((l['partPatient'] as num?) ?? 0).toInt() + (restituer ? mt : -mt);
            delta += restituer ? mt : -mt;
            l['partTiers'] = tiers < 0 ? 0 : tiers;
            l['partPatient'] = partPat < 0 ? 0 : partPat;
            return l;
          }()
      ];
      final numeros = {...((fac['piecesTiers'] as List?) ?? const []).map((x) => '$x')};
      restituer ? numeros.remove('${piece['numero']}') : numeros.add('${piece['numero']}');
      m.collection('factures').mettreAJour(fac['id'], {
        'lignes': lignes,
        'partPatient': (((fac['partPatient'] as num?) ?? 0).toInt() + delta) < 0 ? 0 : ((fac['partPatient'] as num?) ?? 0).toInt() + delta,
        'partTiers': (((fac['partTiers'] as num?) ?? 0).toInt() - delta) < 0 ? 0 : ((fac['partTiers'] as num?) ?? 0).toInt() - delta,
        'piecesTiers': numeros.toList(),
        if (fac['reliquat'] is num) 'reliquat': (((fac['reliquat'] as num).toInt() + delta) < 0 ? 0 : (fac['reliquat'] as num).toInt() + delta),
      }, journaliser: false);
      m.journaliser(restituer ? 'Facture à un tiers : part du patient rétablie' : 'Facture à un tiers : part du patient réduite', 'M8', 'facture', '${fac['numero']}', null,
          {'pièce': piece['numero'], 'variation': delta});
      n++;
    }
    return n;
  }

  /// ABANDONNER un brouillon (archivé, jamais supprimé : RG-14), avec son motif.
  Map<String, Object?> abandonner(Object? id, String? motif) {
    final r = _refusDroitEmettre('Abandonner un brouillon de facture à un tiers', 'FACTURE_TIERS_RESERVEE');
    if (r != null) return r;
    final f = colFactures.parId(id);
    if (f == null || f['statut'] == 'archive') return _non('FACTURE_TIERS_INTROUVABLE', 'La facture à un tiers « $id » n’existe pas.', 'Choisir une pièce de la liste.');
    if (f['statut'] != d.statutFactureTiersBrouillon) return _non('FACTURE_TIERS_EMISE', 'La facture ${f['numero']} est émise : elle ne se retire pas, elle se corrige par un avoir.', 'Émettre un avoir.');
    if ((motif ?? '').trim().isEmpty) return _non('FACTURE_TIERS_MOTIF_ABSENT', 'Le motif est obligatoire.', 'Dire pourquoi le brouillon est abandonné.');
    colFactures.archiver(id);
    m.journaliser('Facture à un tiers : brouillon abandonné', 'M9', 'FactureTiers', '$id', {'statut': 'brouillon'}, {'statut': 'archive', 'motif': motif!.trim()});
    return {'ok': true, 'id': id};
  }

  // --- La créance, le règlement, le lettrage ---------------------------------------------------------------------------------------------
  int creance(Map<String, Object?> f) => d.tiersCreanceFacture(f, colLettrages.actives);
  int resteNonLettre(Map<String, Object?> r) => d.tiersResteNonLettre(r, colLettrages.actives);
  List<Map<String, Object?>> piecesEmises() => colFactures.actives.where(d.tiersEstEmise).toList();
  List<Map<String, Object?>> lettragesDe(Map<String, Object?> f) => colLettrages.actives.where((l) => d.tiersLieAFacture(l, f)).toList();

  /// La balance âgée des tiers à [date] (les deux circuits).
  Map<String, Object?> creances([String? date]) =>
      d.tiersCreances(date: date ?? aujourdhui, factures: colFactures.actives, lettrages: colLettrages.actives, reglements: colReglements.actives, bornes: bornes(date));

  Map<String, Object?> reglement(Map<String, Object?> o) {
    final v = d.tiersValiderReglement(role: role, gestes: _gestes, saisie: o, tiersVersions: colTiers.actives, reglements: colReglements.actives, aujourdhui: aujourdhui);
    if (!v.ok) return _refus(v.refus!);
    final champs = v.donnees!;
    final clos = _exerciceClos('${champs['date']}');
    if (clos != null) return clos;
    final numero = d.numeroSuivant(d.serieReglementsTiers, date: champs['date'], existants: colReglements.toutes);
    final ins = colReglements.inserer({'numero': numero, ...champs, 'recuPar': auteur, 'recuLe': _horloge().toIso8601String()}, prefixe: 'RTP');
    m.journaliser('Facture à un tiers : règlement reçu', 'M9', 'reglementsTiers', '${ins.fiche['id']}', null, {'numero': numero, 'tiersCode': champs['tiersCode'], 'montant': champs['montant'], 'reference': champs['referencePaiement']});
    return {'ok': true, 'id': ins.fiche['id'], 'numero': numero};
  }

  Map<String, Object?> lettrer(Object? reglementId, List<Map<String, Object?>> affectations) {
    final reglement = colReglements.parId(reglementId);
    final r = d.tiersLettrer(role: role, gestes: _gestes, reglement: reglement, affectations: affectations, factures: colFactures.actives, lettrages: colLettrages.actives);
    if (!r.ok) return _refus(r.refus!);
    final ids = <Object?>[];
    for (final a in affectations) {
      final f = colFactures.parId(a['factureTiersId'])!;
      final mt = a['montant'] is num ? a['montant'] as num : num.parse('${a['montant']}');
      final ins = colLettrages.inserer({
        'reglementId': reglement!['id'],
        'reglementNumero': reglement['numero'],
        'reglementRef': reglement['referencePaiement'],
        'factureTiersId': f['id'],
        'factureNumero': f['numero'],
        'tiersCode': reglement['tiersCode'],
        'montant': mt.toInt(),
        'date': aujourdhui,
        'lettrePar': auteur,
      }, prefixe: 'LTP');
      ids.add(ins.fiche['id']);
      m.journaliser('Facture à un tiers : lettrage', 'M9', 'lettragesTiers', '${ins.fiche['id']}', null, {'reglement': reglement['numero'], 'facture': f['numero'], 'montant': mt});
    }
    return {'ok': true, ...r.donnees!, 'ids': ids};
  }

  Map<String, Object?> delettrer(Object? id, String? motif) {
    final r = _refusDroitCorriger('Délettrer un règlement de tiers payeur', 'LETTRAGE_TIERS_RESERVE');
    if (r != null) return r;
    final l = colLettrages.parId(id);
    if (l == null || l['statut'] == 'archive') return _non('LETTRAGE_TIERS_INTROUVABLE', 'Le lettrage « $id » n’existe pas ou est déjà défait.', 'Choisir un lettrage de la liste.');
    if ((motif ?? '').trim().isEmpty) return _non('LETTRAGE_TIERS_MOTIF_ABSENT', 'Le motif du délettrage est obligatoire.', 'Dire pourquoi le lettrage est défait.');
    colLettrages.archiver(id);
    m.journaliser('Facture à un tiers : lettrage défait', 'M9', 'lettragesTiers', '$id', {'montant': l['montant'], 'facture': l['factureNumero']}, {'statut': 'archive', 'motif': motif!.trim()});
    return {'ok': true, 'id': id};
  }
}

/// LA GARDE DU MAGASIN : une facture à un tiers née des lignes, ÉMISE, ne se réécrit jamais (mêmes champs que `tiersRefusRejeu`, tenu aussi par la mère au rejeu). Un brouillon se complète.
String? gardeFactureTiersLignes(Magasin m, String operation, Map<String, Object?> apres) {
  if (operation != 'modifier') return null;
  final avant = m.collection(d.colFacturesTiers).parId(apres['id']);
  final r = d.tiersRefusRejeu(avant, apres);
  return r == null ? null : '${r['code']} : ${r['motif']}';
}

/// Une version de tiers, un règlement, un lettrage ne se réécrivent pas : seuls la fermeture d'une version (`dateFin`) et l'archive passent.
String? gardeFigeeTiers(Magasin m, String collection, String operation, Map<String, Object?> apres, List<String> figes) {
  if (operation != 'modifier') return null;
  final avant = m.collection(collection).parId(apres['id']);
  if (avant == null) return null;
  for (final k in figes) {
    if ('${avant[k]}' != '${apres[k]}') return 'FICHE_TIERS_FIGEE : le champ « $k » d’un règlement, d’un lettrage ou d’une version ne se réécrit pas (nouvelle version datée, avoir ou délettrage motivé).';
  }
  return null;
}
