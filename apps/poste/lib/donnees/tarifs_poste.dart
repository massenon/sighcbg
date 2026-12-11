import 'package:sigh_domaine/sigh_domaine.dart';

import 'magasin.dart';

/// LE RÉFÉRENTIEL DE PRIX UNIQUE AU POSTE (PRD-TARIFS, lot T6) : la colle entre les fonctions pures de `packages/domaine/lib/src/tarifs/tarifs.dart` (rejouées sur les
/// vecteurs de la maquette) et le magasin du poste. Aucune règle ici : la résolution du prix, la proposition, la décision, le contrôle d'usage, la date passée et la
/// pro-forma sont celles du domaine. Ce fichier ne fait qu'assembler les fiches, écrire ce que le domaine rend, journaliser (RG-12) et tenir les collections de lecture.
///
/// COLLECTIONS. `tarifs` (l'identité d'une prestation) et `versionsTarif` (une ligne par version, immuable pour ce qui est du prix) sont de FAMILLE R : la mère seule les
/// écrit, un fileul les reçoit par le journal de configuration et ne peut pas les écrire (garde « réglé sur la mère », `CONFIGURATION_DE_LA_MERE`). Un fileul ne
/// décide ni ne propose directement : il DÉPOSE une demande (`propositionsTarif`, famille B, ajout seul) que la mère applique après avoir refait les mêmes contrôles
/// sous le rôle de l'auteur de la demande ; le verdict (appliquée ou refusée, code et motif) revient au fileul par la même collection.
///
/// `actes`, `analyses` et `catalogueTarifs` ne sont plus que des PROJECTIONS de lecture (prix en vigueur aujourd'hui), reconstruites par la MÈRE au démarrage, à chaque
/// décision et au changement de jour ; un fileul les reçoit avec la configuration. Aucun lecteur de prix ne les relit : tous passent par [lire] et l'accesseur daté.
/// Les genres de demande de la décision AD du 23/11/2026 : le « Oui » d'un poste rattaché (proposition) et la décision signée (validation à distance).
const String genreAvisOui = 'avisOui';
const String genreDecisionSignee = 'decisionSignee';

class IssueTarif {
  const IssueTarif({this.refus, this.version, this.demande, this.valideeEnUnGeste = false, this.rapport, this.reutilise = false, this.proposition = false});

  /// Décision AD du 23/11/2026 : sur un poste rattaché, un « Oui » vaut PROPOSITION (la décision revient à la DAF ou à la Direction sur la mère), même celui de la Direction.
  final bool proposition;

  /// La prestation de prix du produit existait déjà (fiche recréée, reprise) : aucune seconde version 1 n'est posée.
  final bool reutilise;
  final RefusTarif? refus;

  /// La version écrite (mère) ou, pour une proposition d'un fileul, la version telle que la mère l'écrira (aperçu).
  final Map<String, Object?>? version;

  /// La demande déposée à la mère (fileul) : jamais une version écrite localement.
  final Map<String, Object?>? demande;
  final bool valideeEnUnGeste;

  /// « Oui à tout » : acceptées, refusées nommées, exclues.
  final DecisionEnBloc? rapport;
  bool get ok => refus == null;
  bool get depose => demande != null;
}

class _Cache {
  ReferentielTarifs? h;
  bool sale = true;
}

class TarifsPoste {
  TarifsPoste(
    this.m, {
    required this.role,
    required this.auteur,
    this.fileul = false,
    this.libelles = const {},
    this.peutEditerEcran = false,
    this.peutEditerPour,
    this.peutProposerPrixAchat = false,
    this.peutProposerPrixAchatPour,
    this.peutProposerReception = false,
    this.peutProposerReceptionPour,
    DroitsGestes Function()? gestes,
    DateTime Function()? horloge,
    this.etiquette = 'P',
  })  : _horloge = horloge ?? DateTime.now,
        _gestes = gestes;
  final Magasin m;
  final String role;
  final String Function() auteur;

  /// Le poste est un fileul rattaché à une mère : il lit, il ne peut pas écrire une version.
  final bool fileul;
  final Map<String, String> libelles;

  /// Le droit d'ÉDITER l'écran « Tarifs et prix » (fiches RBAC) de l'agent connecté.
  final bool peutEditerEcran;

  /// Le droit d'éditer l'écran, pour un AUTRE rôle (la mère qui applique la demande d'un fileul sous le rôle de son auteur). `null` : seuls les rôles de décision.
  final bool Function(String role)? peutEditerPour;

  /// Le droit de PROPOSER le prix d'achat d'un produit (modifier « Référentiel produits », importer le jeu `tarifs-produits`, modifier les réceptions d'achats) : jamais celui d'éditer « Tarifs et prix ».
  final bool peutProposerPrixAchat;

  /// Le même droit pour un AUTRE rôle (la mère qui applique la demande d'un fileul sous le rôle de son auteur). `null` : seuls les rôles qui détiennent le geste de décider.
  final bool Function(String role)? peutProposerPrixAchatPour;

  /// Le droit de MODIFIER l'écran des réceptions d'achats (`m7-receptions`), qui est l'autorité de la proposition née d'une réception : jamais celui de modifier « Référentiel produits ».
  final bool peutProposerReception;

  /// Le même droit pour un AUTRE rôle (la mère qui applique la demande d'un fileul). `null` : seuls les rôles qui détiennent le geste de décider.
  final bool Function(String role)? peutProposerReceptionPour;
  final DateTime Function() _horloge;
  final DroitsGestes Function()? _gestes;

  /// Les gestes réservés EN FORCE (matrice des droits : fiches `rbac` ET origine), relus à chaque appel : rien n'est mis en cache, une décision prise à l'instant vaut à
  /// la lecture suivante. AUCUN nom de rôle n'est écrit ici : décider et dater dans le passé sont deux gestes de la matrice.
  DroitsGestes get gestes => (_gestes ?? () => DroitsGestes(fiches: m.collection('rbac').actives))();

  /// Les libellés des rôles qui détiennent le geste de date passée, DÉRIVÉS de la matrice (info-bulle et refus).
  List<String> get profilsDatePassee {
    final g = gestes;
    final roles = {...libelles.keys, ...?gesteReserve(gesteDaterPrixPasse)?.rolesDefaut};
    return [for (final r in g.rolesAvec(gesteDaterPrixPasse, roles)) (libelles[r] ?? r)];
  }

  /// Les libellés des rôles qui détiennent le geste de DÉCIDER, dérivés de la matrice.
  List<String> get profilsDecider {
    final roles = {...libelles.keys, ...?gesteReserve(gesteDeciderPrix)?.rolesDefaut};
    return [for (final r in gestes.rolesAvec(gesteDeciderPrix, roles)) (libelles[r] ?? r)];
  }

  /// L'étiquette du poste, qui rend unique l'identifiant d'une demande déposée.
  final String etiquette;

  static final Expando<_Cache> _caches = Expando('tarifs');

  /// Le référentiel du magasin, indexé une fois et relu dès qu'une des deux collections change.
  static ReferentielTarifs lire(Magasin m) {
    var c = _caches[m];
    if (c == null) {
      c = _caches[m] = _Cache();
      void sale() => c!.sale = true;
      m.collection(tarCollectionTarifs).addListener(sale);
      m.collection(tarCollectionVersions).addListener(sale);
    }
    if (c.sale || c.h == null) {
      c.h = ReferentielTarifs(m.collection(tarCollectionTarifs).toutes, m.collection(tarCollectionVersions).toutes);
      c.sale = false;
    }
    return c.h!;
  }

  /// Les pièces que le contrôle d'usage lit SUR LES LIGNES.
  static PiecesTarif pieces(Magasin m) => PiecesTarif(
      factures: m.collection('factures').toutes, demandesAnalyses: m.collection('demandesAnalyses').toutes, demandesImagerie: m.collection('demandesImagerie').toutes);

  /// Le JOUR (`AAAA-MM-JJ`) d'une date : aucune horloge lue ici, l'appelant fournit la sienne.
  static String jour(DateTime d) => tarIso(d);

  // --- Les lecteurs : UN accesseur, le prix de la version en vigueur à la date de la PIÈCE -------------------------------------------------------------------

  /// `PR.tarifALaDate(code, date, assure)` : les trois espaces de codes et les alias. [date] est celle de la pièce (jamais l'horloge au moment du calcul) ;
  /// [aujourdhui] ne sert que quand la date est vide.
  static ResolutionTarif prix(Magasin m, Object? code, Object? date, bool assure, {required DateTime aujourdhui}) =>
      lire(m).aLaDate(code, date, assure, aujourdhui: tarIso(aujourdhui));

  /// Les prestations du référentiel que `actes` rangeait : les fiches d'ACTE avec le prix EN VIGUEUR à [date] (`prix`, `prixAssure`, `nonCouvert`, `assurable`). Le
  /// libellé de facturation et le secteur viennent de la prestation. Un acte sans prix en vigueur porte `prix: null` (« à valider »), jamais un zéro.
  static List<Map<String, Object?>> actes(Magasin m, {required DateTime aujourdhui, Object? date}) {
    final h = lire(m);
    final j = tarJourDe(date, tarIso(aujourdhui));
    final out = <Map<String, Object?>>[];
    for (final p in h.tarifs) {
      if (p['statut'] == 'archive' || p['codeActe'] == null) continue;
      final s = h.instantane(p, j);
      out.add({
        'id': 'ACT-${p['code']}',
        // Le code de la PRESTATION au référentiel (celui des versions de prix et des caractéristiques du catalogue) : à lire tel quel, jamais en retirant un préfixe de l'id.
        'codePrestation': p['code'],
        'code': p['codeActe'],
        'libelle': p['libelle'],
        'secteur': p['secteur'] ?? '',
        'famille': p['famille'],
        'prix': s?.na,
        if (p['codeGrille'] != null) 'codeTarif': p['codeGrille'],
        if (s != null && s.etatAssure == 'montant') 'prixAssure': s.pa,
        'nonCouvert': s?.nc ?? false,
        if (p.containsKey('assurable')) 'assurable': p['assurable'],
        'tarifProvisoire': s?.provisoire ?? false,
        if (p['source'] != null) 'source': p['source'],
        // Le groupe de taxe DGI de la prestation (Configuration v2, 07/12/2026) : vide tant que le comptable ne l'a pas réglé.
        if (mecefGroupeTaxeDePrestation(p) != null) 'groupeTaxe': mecefGroupeTaxeDePrestation(p),
      });
    }
    return out;
  }

  /// Le prix en vigueur à [date] d'une ANALYSE (espace des codes d'analyse), selon la carte ; `null` : pas de prix (« à valider »).
  static num? prixAnalyse(Magasin m, Object? code, {required DateTime aujourdhui, Object? date, bool assure = false}) =>
      lire(m).prixAnalyse(code, date, assure, aujourdhui: tarIso(aujourdhui)).montant;

  /// Le prix en vigueur à [date] d'un ACTE (espace des codes d'acte), selon la carte et la règle historique de la prescription.
  static num? prixActe(Magasin m, Object? code, {required DateTime aujourdhui, Object? date, bool assure = false}) =>
      lire(m).prixActe(code, date, assure, aujourdhui: tarIso(aujourdhui)).montant;

  /// Le prix d'une ligne de GRILLE (imagerie, soins AMI, certificats) : la forme de l'ancien `D.tarifPrix`.
  static ResolutionTarif prixGrille(Magasin m, Object? code, {required DateTime aujourdhui, Object? date, bool assure = false}) =>
      lire(m).prixGrille(code, date, assure, aujourdhui: tarIso(aujourdhui));

  /// Les analyses du catalogue (le MODÈLE : désignation, catégorie, échantillon, délai) avec le prix EN VIGUEUR à [date] (la colonne que [assure] décide). `prix` vaut `null`
  /// quand aucun prix n'est en vigueur (« à valider »), jamais un zéro. Le catalogue est la collection `analyses` quand le jeu la porte, le référentiel livré sinon.
  static List<Map<String, Object?>> analyses(Magasin m, {required DateTime aujourdhui, Object? date, bool assure = false}) {
    final base = m.collection('analyses').actives;
    final modele = base.isNotEmpty ? base : m.referentiel('analyses');
    final h = lire(m);
    final j = tarJourDe(date, tarIso(aujourdhui));
    return [
      for (final a in modele)
        {
          ...a,
          'prix': h.prixAnalyse(a['code'], j, assure, aujourdhui: j).connu ? h.prixAnalyse(a['code'], j, assure, aujourdhui: j).montant : null,
          // Le groupe de taxe DGI de l'analyse, lu sur sa fiche tarifée (Configuration v2, 07/12/2026).
          if (mecefGroupeTaxeDePrestation(h.parAnalyse['${a['code']}'] ?? h.parCode['${a['code']}']) != null)
            'groupeTaxe': mecefGroupeTaxeDePrestation(h.parAnalyse['${a['code']}'] ?? h.parCode['${a['code']}']),
        }
    ];
  }

  /// Les types de chambre (la nomenclature livrée) avec le prix de la JOURNÉE en vigueur à [date] : la journée facturée est une prestation du référentiel (`HO01` à `HO03`).
  static List<Map<String, Object?>> typesChambre(Magasin m, {required DateTime aujourdhui, Object? date}) {
    final h = lire(m);
    final j = tarJourDe(date, tarIso(aujourdhui));
    final out = <Map<String, Object?>>[];
    var i = 0;
    for (final t in m.referentiel('typesChambre')) {
      i++;
      final code = 'HO${i < 10 ? '0' : ''}$i';
      final r = h.prixActe(code, j, false, aujourdhui: j);
      out.add({...t, 'code': code, 'tarif': r.connu ? r.montant : t['tarif']});
    }
    return out;
  }

  /// La JOURNÉE d'hospitalisation par type de chambre (`standard`, `vip`, `vvip`) au prix EN VIGUEUR à [date] (T12 : la journée est une prestation du référentiel, `HO01` à
  /// `HO03`). Vide quand le magasin ne porte pas la nomenclature : le lecteur retombe alors sur la nomenclature livrée du domaine, jamais sur un zéro.
  static Map<String, num> tarifsJournee(Magasin m, {required DateTime aujourdhui, Object? date}) => {
        for (final t in typesChambre(m, aujourdhui: aujourdhui, date: date))
          if (t['tarif'] is num) '${t['id']}': t['tarif'] as num
      };

  /// L'entrée de GRILLE d'un code (imagerie, soins AMI, certificats) : libellé de la grille, famille, assurabilité et les deux colonnes EN VIGUEUR à [date], dans la forme que
  /// l'ancien catalogue tarifaire donnait à ses lecteurs. `null` : le code n'est pas une ligne de grille du référentiel.
  /// [ouCode] : un code absent de la grille se cherche aussi parmi les codes de prestation (un type de pièce rattaché à une prestation créée par « Tarifer », qui n'a pas de ligne de grille).
  static Map<String, Object?>? entreeGrille(Magasin m, Object? code, {required DateTime aujourdhui, Object? date, bool ouCode = false}) {
    final h = lire(m);
    final p = h.parGrille['$code'] ?? (ouCode ? h.parCode['$code'] : null);
    return p == null ? null : _entreeGrille(h, p, tarJourDe(date, tarIso(aujourdhui)));
  }

  /// Toutes les lignes de grille du référentiel (filtrées par [famille] : `AMI`, `GYNECO`, `CERTIFICAT`, `IMAGERIE`, `LABO`, `CONSULTATION`), avec les prix en vigueur.
  static List<Map<String, Object?>> grille(Magasin m, {required DateTime aujourdhui, Object? date, String? famille}) {
    final h = lire(m);
    final j = tarJourDe(date, tarIso(aujourdhui));
    return [
      for (final p in h.tarifs)
        if (p['statut'] != 'archive' && p['codeGrille'] != null && (famille == null || p['famille'] == famille)) _entreeGrille(h, p, j)
    ];
  }

  static Map<String, Object?> _entreeGrille(ReferentielTarifs h, Map<String, Object?> p, String jour) {
    final s = h.instantane(p, jour);
    return {
      'id': 'TAR-${p['codeGrille']}',
      'statut': 'actif',
      'code': p['codeGrille'],
      'libelle': p['libelleGrille'] ?? p['libelle'],
      'famille': p['famille'],
      'prixNonAssure': s?.na,
      'prixAssure': (s == null || s.nc) ? null : s.pa,
      'nonCouvert': s?.nc ?? false,
      if (p.containsKey('assurable')) 'assurable': p['assurable'],
      'prixAValider': s == null || s.na == null || (s.pa == null && !s.nc && p['assurable'] != false) || s.provisoire,
      if (p['source'] != null) 'source': p['source'],
    };
  }

  /// La prestation (l'identité) d'un code d'ACTE : libellé de facturation, secteur, famille. `null` : inconnu.
  static Map<String, Object?>? prestationActe(Magasin m, Object? code) => lire(m).parActe['$code'];

  /// Les secteurs des actes (code d'acte vers secteur) : ce que les points de ventes, le coût d'activité et le pilotage lisent pour ranger une ligne par secteur.
  static List<Map<String, Object?>> actesPourSecteurs(Magasin m) => [
        for (final p in lire(m).tarifs)
          if (p['statut'] != 'archive' && p['codeActe'] != null) {'code': p['codeActe'], 'libelle': p['libelle'], 'secteur': p['secteur'] ?? ''}
      ];

  // --- Le contexte d'un geste ------------------------------------------------------------------------------------------------------------------------------

  String get aujourdhui => tarIso(_horloge());

  ReferentielTarifs get h => lire(m);

  ContexteTarif contexte({String? pourRole, String? pourAuteur, bool? pourFileul, bool reception = false, ReferentielTarifs? referentiel}) {
    final r = pourRole ?? role;
    return ContexteTarif(
      referentiel: referentiel ?? lire(m),
      aujourdhui: aujourdhui,
      role: r,
      auteur: pourAuteur ?? auteur(),
      peutEditerEcran: pourRole == null ? peutEditerEcran : (peutEditerPour?.call(r) ?? gestes.peut(r, gesteDeciderPrix)),
      peutProposerProduit: reception
          ? (pourRole == null ? peutProposerReception : (peutProposerReceptionPour?.call(r) ?? gestes.peut(r, gesteDeciderPrix)))
          : ((pourRole == null ? peutProposerPrixAchat : (peutProposerPrixAchatPour?.call(r) ?? gestes.peut(r, gesteDeciderPrix))) && gestes.peut(r, gesteProposerPrixAchat)),
      produits: m.collection('produits').toutes,
      peutDecider: gestes.peut(r, gesteDeciderPrix),
      peutDatePassee: gestes.peut(r, gesteDaterPrixPasse),
      profilsDatePassee: profilsDatePassee,
      fileul: pourFileul ?? fileul,
      libelles: libelles,
      pieces: pieces(m),
    );
  }

  bool get peutDecider => gestes.peut(role, gesteDeciderPrix);
  /// Proposer un prix d'achat depuis « Référentiel produits » : le droit d'éditer l'écran ET le geste réservé `tarif_proposer_achat` (décision du 16/11/2026). Le moteur le refait.
  bool get peutProposerPrixAchatEcran => peutProposerPrixAchat && gestes.peut(role, gesteProposerPrixAchat);
  bool get peutDaterPasse => gestes.peut(role, gesteDaterPrixPasse);
  bool get peutProposer => peutEditerEcran;

  // --- Proposer ---------------------------------------------------------------------------------------------------------------------------------------

  /// Propose une version. Sur la MÈRE : écrit la version (et l'identité d'une prestation créée). Sur un FILEUL : la même vérification, puis DÉPÔT d'une demande que la
  /// mère applique : rien n'est écrit dans `versionsTarif` (famille R).
  IssueTarif proposer(DemandeProposition d) {
    if (fileul) {
      final r = tarProposer(contexte(pourFileul: false), d);
      if (!r.ok) return IssueTarif(refus: r.refus);
      final dem = _deposer('proposition', {
        'code': d.code,
        'prixNonAssure': d.prixNonAssure,
        'prixAssure': d.prixAssure,
        'etatAssure': d.etatAssure ?? 'montant',
        'dateEffet': d.dateEffet,
        'motif': d.motif,
        if (d.datePassee) 'datePassee': true,
        if (d.valider) 'valider': true,
        if (d.confirmerProvisoire) 'confirmerProvisoire': true,
        if (d.creation != null) 'creation': d.creation,
        if (d.assurable != null) 'assurable': d.assurable,
      });
      return IssueTarif(demande: dem, version: r.valeur!.version, valideeEnUnGeste: d.valider);
    }
    final r = tarProposer(contexte(), d);
    if (!r.ok) return IssueTarif(refus: r.refus);
    return IssueTarif(version: _ecrireProposition(r.valeur!), valideeEnUnGeste: r.valeur!.valideeEnUnGeste);
  }

  Map<String, Object?> _ecrireProposition(PropositionTarif p) {
    final code = '${p.version['code']}';
    if (p.identite != null) m.collection(tarCollectionTarifs).inserer(p.identite!);
    m.journaliser('Changement de prix : ${p.journalAction}', 'CFG', 'prix', code, null, p.journalExtra);
    m.collection(tarCollectionVersions).inserer(p.version);
    if (p.valideeEnUnGeste) _apresDecision(code, '${p.version['decidePar']}', '${p.version['proposeRole']}');
    return p.version;
  }

  // --- Les PRODUITS : le prix d'achat versionné ---------------------------------------------------------------------------------------------------------

  /// Propose un changement du PRIX D'ACHAT d'un produit (jamais un écrasement de la fiche : une version AJOUTÉE, datée, soumise au Oui ou au Non). RG-02 : un médicament se facture au prix
  /// d'achat, sans marge, refusé en nommant. Sur la MÈRE : écrit la version. Sur un FILEUL : la même vérification, puis DÉPÔT d'une demande que la mère applique (famille R).
  IssueTarif proposerPrixAchat(DemandeProduit d) {
    final produits = m.collection('produits').toutes;
    if (fileul) {
      final r = tarProposerProduit(contexte(pourFileul: false), d, produits: produits);
      if (!r.ok) return IssueTarif(refus: r.refus);
      final dem = _deposer('propositionProduit', {
        'code': d.code,
        'prixAchat': d.prixAchat,
        if (d.prixVente != null) 'prixVente': d.prixVente,
        'dateEffet': d.dateEffet,
        'motif': d.motif,
        if (d.datePassee) 'datePassee': true,
        if (d.valider) 'valider': true,
        if ((d.source ?? '').isNotEmpty) 'source': d.source,
        if (d.importJeu != null) 'importJeu': d.importJeu,
        if (d.importLot != null) 'importLot': d.importLot,
        if (d.reception) 'reception': true,
      });
      return IssueTarif(demande: dem, version: r.valeur!.version, valideeEnUnGeste: d.valider);
    }
    final r = tarProposerProduit(contexte(), d, produits: produits);
    if (!r.ok) return IssueTarif(refus: r.refus);
    return IssueTarif(version: _ecrireProposition(r.valeur!), valideeEnUnGeste: r.valeur!.valideeEnUnGeste);
  }

  /// LA PROPOSITION NÉE D'UNE RÉCEPTION D'ACHAT : une réception à un autre prix que celui en vigueur à sa date OUVRE une proposition de changement du prix d'achat (date d'effet = date de réception,
  /// motif « prix constaté à la réception n° … »), une seule par produit, JAMAIS bloquante : la réception, le stock et le CUMP sont écrits par l'écran avant, un refus du moteur se DIT sans rien
  /// défaire, et jamais une écriture directe du prix. Aucun prix ne change avant le Oui. Sur la MÈRE : écrit la version. Sur un FILEUL : même vérification, puis DÉPÔT d'une demande
  /// (`reception: true`) que la mère applique sous l'autorité de MODIFIER les réceptions. Rend l'issue du moteur et, pour un fileul, la demande déposée.
  ///
  /// ZÉRO DÉCALAGE (Direction, 06/12/2026) : pour un article cédé au prix d'achat (RG-02, catégorie sans marge) dont la réception a recalculé le PAMP (`cump`, écrit par l'écran AVANT cet
  /// appel), le prix proposé est le PAMP et la version est VALIDÉE aussitôt par la décision de la Direction (« le PAMP de la dernière réception validée est le prix de cession immédiat ») :
  /// la pièce de caisse (qui lit le prix d'achat en vigueur) dit alors le PAMP que la pharmacie affiche. Les contrôles du moteur commun (date d'effet, pièces déjà émises à cette date)
  /// restent ceux de toute version : un refus se DIT, la réception n'est jamais bloquée. Une proposition déjà en attente ne l'arrête pas : RG-02 l'emporte, elle est
  /// close et tracée ([motifRemplaceeParPamp]). Sur un FILEUL, la demande déposée porte `pampReception` ; la mère clôt la proposition et écrit la version.
  ({IssuePrixReception issue, Map<String, Object?>? version, Map<String, Object?>? demande}) proposerPrixReception(
      {required Map<String, Object?> produit, required Object? prixRecu, Object? date, required String reference}) {
    final pamp = produit['categorie'] == tarCategorieSansMarge ? stkPampVersion(produit) : null;
    // RG-02 L'EMPORTE sur une proposition ouverte (arbitrage du 07/12/2026) : pour un médicament, le moteur juge la version au PAMP comme si la proposition en attente était close ;
    // si la version passe, la proposition est CLOSE et tracée (« remplacée par le PAMP de la réception n° … »), jamais un « deja_ouverte ».
    final attentes = pamp == null ? const <Map<String, Object?>>[] : _attentes('${produit['code']}');
    final i = tarProposerPrixReception(contexte(pourFileul: false, reception: true, referentiel: _sansAttentes(attentes)),
        produit: produit, prixRecu: pamp ?? prixRecu, date: date, reference: reference, produits: m.collection('produits').toutes);
    if (i.etat != 'ouverte') return (issue: i, version: null, demande: null);
    if (pamp != null) {
      if (!fileul) _clorePourPamp(attentes, reference, par: auteur(), roleDecision: role);
      return _validerAuPamp(i, reference);
    }
    if (fileul) {
      final dem = _deposer('propositionProduit', {
        'code': i.code,
        'prixAchat': i.prix,
        'dateEffet': i.dateEffet,
        'motif': i.proposition!.version['motif'],
        if (i.proposition!.version['datePassee'] == true) 'datePassee': true,
        'source': i.proposition!.version['source'],
        'reception': true,
      });
      return (issue: i, version: i.proposition!.version, demande: dem);
    }
    return (issue: i, version: _ecrireProposition(i.proposition!), demande: null);
  }

  /// La proposition au PAMP née d'une réception, VALIDÉE par la décision de la Direction du 06/12/2026 (aucun Oui à attendre : la règle est tranchée). La version dit qui a décidé (la
  /// règle) et pourquoi (le motif cite la réception).
  ({IssuePrixReception issue, Map<String, Object?>? version, Map<String, Object?>? demande}) _validerAuPamp(IssuePrixReception i, String reference) {
    final p = i.proposition!;
    final v = <String, Object?>{
      ...p.version,
      'motif': stkMotifVersionPamp(reference),
      'source': 'PAMP réception $reference',
      'statut': 'valide',
      'decidePar': p.version['proposePar'],
      'decideLe': p.version['proposeLe'],
      'roleDecision': p.version['proposeRole'],
      'motifDecision': stkMotifVersionPamp(reference),
      'pampReception': true,
    };
    if (fileul) {
      final dem = _deposer('propositionProduit', {
        'code': i.code,
        'prixAchat': i.prix,
        'dateEffet': i.dateEffet,
        'motif': v['motif'],
        if (v['datePassee'] == true) 'datePassee': true,
        'source': v['source'],
        'reception': true,
        'pampReception': true,
        'referenceReception': reference,
      });
      return (issue: i, version: v, demande: dem);
    }
    return (issue: i, version: _ecrireVersionPamp(p, motif: '${v['motif']}', source: '${v['source']}'), demande: null);
  }

  /// Les propositions EN ATTENTE du produit [code].
  List<Map<String, Object?>> _attentes(String code) => [for (final v in h.versionsDe(code)) if (v['statut'] == 'propose') v];

  /// Le référentiel tel qu'il serait une fois [attentes] closes (`null` : rien à clore, le référentiel du magasin).
  ReferentielTarifs? _sansAttentes(List<Map<String, Object?>> attentes) {
    if (attentes.isEmpty) return null;
    final ids = {for (final v in attentes) '${v['id']}'};
    return ReferentielTarifs(h.tarifs, [for (final v in h.versions) ids.contains('${v['id']}') ? {...v, 'statut': 'retire'} : v]);
  }

  /// Le motif qui clôt une proposition remplacée par le PAMP d'une réception (RG-02).
  static String motifRemplaceeParPamp(String reference) => 'remplacée par le PAMP de la réception n° $reference (prix de cession au prix d’achat, sans marge)';

  /// MÈRE : CLÔT les propositions [attentes] remplacées par le PAMP de la réception [reference] (RG-02 l'emporte) : retirées, motivées, journalisées ; elles restent lisibles (RG-14).
  void _clorePourPamp(List<Map<String, Object?>> attentes, String reference, {required String par, required String roleDecision}) {
    final col = m.collection(tarCollectionVersions);
    for (final v in attentes) {
      final motif = motifRemplaceeParPamp(reference);
      col.mettreAJour(v['id'], {'statut': 'retire', 'motifDecision': motif, 'decidePar': par, 'decideLe': aujourdhui, 'roleDecision': roleDecision});
      m.journaliser('Changement de prix : proposition remplacée par le PAMP de la réception', 'CFG', 'prix', '${v['code']}', {'statut': 'propose'}, {'statut': 'retire', 'motif': motif});
    }
  }

  /// MÈRE : écrit la version au PAMP, VALIDÉE par la règle (décision de la Direction du 06/12/2026, arbitrage de clôture du 07/12/2026), pour la réception validée ici ou chez un fileul
  /// ([appliquerDemandes]). Une seule écriture, la même pour les deux chemins.
  Map<String, Object?> _ecrireVersionPamp(PropositionTarif p, {required String motif, required String source}) {
    final v = <String, Object?>{
      ...p.version,
      'motif': motif,
      'source': source,
      'statut': 'valide',
      'decidePar': p.version['proposePar'],
      'decideLe': p.version['proposeLe'],
      'roleDecision': p.version['proposeRole'],
      'motifDecision': motif,
      'pampReception': true,
    };
    return _ecrireProposition(PropositionTarif(
        version: v, identite: p.identite, valideeEnUnGeste: true, journalAction: 'validation au PAMP de la réception', journalExtra: {...p.journalExtra, 'pampReception': true}));
  }

  /// L'ANNULATION d'une réception défait la version posée au PAMP par [proposerPrixReception] (elle n'est pas une proposition : `retirer` la refuserait). La version passe « retirée »,
  /// motivée, journalisée ; le prix d'achat en vigueur redevient celui d'avant. Rien sur un fileul (la demande déposée n'a pas encore été appliquée par la mère).
  void annulerVersionPamp(String versionId, String motif) {
    if (fileul) return;
    final col = m.collection(tarCollectionVersions);
    final v = col.parId(versionId);
    if (v == null || v['pampReception'] != true || v['statut'] != 'valide') return;
    col.mettreAJour(versionId, {'statut': 'retire', 'motifDecision': motif, 'decideLe': aujourdhui});
    m.journaliser('Changement de prix : retrait de la version au PAMP', 'CFG', 'prix', '${v['code']}', {'statut': 'valide'}, {'statut': 'retire', 'motif': motif});
    projeter(m, _horloge());
  }

  /// LA CRÉATION D'UNE FICHE PRODUIT pose la version 1 de son prix d'achat par la MÊME voie, jamais « à plat sur la fiche ». Un prix absent ou nul pose un `manquant` : l'article se crée « à
  /// valoriser » et ne se facture pas. Si la prestation de prix existe déjà, aucune seconde version 1 n'est posée. Un fileul ne l'écrit pas (famille R) : la fiche reçoit sa version 1 de
  /// reprise à la mère ([assurerProduits]).
  IssueTarif creerPrixProduit(Map<String, Object?> produit, {String? motif, String? source, String? importJeu, String? importLot}) {
    if (produit['code'] == null) return const IssueTarif(refus: RefusTarif('PRODUIT_INTROUVABLE', 'Aucune fiche produit à doter d’un prix d’achat.', 'Créer la fiche produit d’abord.'));
    if (h.parCode['${produit['code']}'] != null) return const IssueTarif(reutilise: true);
    if (fileul) return IssueTarif(refus: tarRefusFileul());
    final r = tarProposerProduit(contexte(), tarDemandeCreationProduit(produit, motif: motif, source: source, importJeu: importJeu, importLot: importLot), produits: m.collection('produits').toutes);
    if (!r.ok) return IssueTarif(refus: r.refus);
    return IssueTarif(version: _ecrireProposition(r.valeur!));
  }

  /// LA MÈRE seulement : chaque produit actif sans prestation de prix reçoit la sienne, ORIGINE « reprise » : le prix d'achat qu'il tient aujourd'hui, jamais un zéro (un prix absent est
  /// `manquant`), SANS date d'effet inventée (la version 1 vaut depuis l'origine). Réparation d'une donnée existante, pas un geste d'agent : aucune ligne de journal par produit, une seule pour le lot.
  static int assurerProduits(Magasin m) {
    final h = lire(m);
    final dotes = {for (final p in h.tarifs) '${p['code']}'};
    final r = tarMigrerProduits(m.collection('produits').actives, origine: 'reprise', dejaDotes: dotes);
    for (final t in r.tarifs) {
      m.collection(tarCollectionTarifs).ajouterSansJournal(t);
    }
    for (final v in r.versions) {
      m.collection(tarCollectionVersions).ajouterSansJournal(v);
    }
    if (r.tarifs.isNotEmpty) m.journaliser('Reprise des prix d’achat des produits', 'CFG', 'prix', 'produits', null, {'produits': r.tarifs.length});
    return r.tarifs.length;
  }

  /// DÉCISION DU 16/11/2026 : une analyse CRÉÉE au catalogue du laboratoire OUVRE aussitôt son identité de prix au référentiel unique (famille LABO, code d'analyse = code de la prestation), SANS AUCUNE
  /// version : état « sans prix en vigueur, à valider ». Elle n'est donc pas facturable (refus nommé `TARIF_A_VALIDER`, jamais un zéro) jusqu'au Oui de la DAF, qui la tarife par le circuit
  /// habituel (proposition, puis Oui ou Non). La DAF est PRÉVENUE (une notification de poste, une seule par analyse). La mère seule écrit (famille R) ; l'opération est rejouable : une analyse déjà
  /// dotée d'une prestation (code d'analyse ou alias) n'est pas touchée. Rend les codes ouverts. L'alerte va aux rôles qui peuvent MODIFIER « Tarifs et prix » (matrice), la DAF d'origine.
  static List<String> assurerAnalyses(Magasin m, {DateTime Function()? horloge}) {
    final h = lire(m);
    // Référentiel absent (poste neuf, avant la reprise) : on n'invente rien, la reprise des prix s'en chargera avec ses propres règles.
    if (h.vide) return const [];
    final ouverts = <String>[];
    for (final a in m.collection('analyses').actives) {
      final code = '${a['code'] ?? ''}'.trim();
      if (code.isEmpty || h.parAnalyse[code] != null || h.parCode[code] != null) continue;
      final libelle = '${a['designation'] ?? a['libelle'] ?? code}';
      m.collection(tarCollectionTarifs).inserer({
        'id': code,
        'code': code,
        'codeAnalyse': code,
        'libelle': libelle,
        'famille': 'LABO',
        'statut': 'actif',
        'source': 'Ouverte à la création de l’analyse au catalogue du laboratoire, sans prix (décision du 16/11/2026)',
      });
      m.journaliser('Analyse créée sans prix : prestation ouverte', 'CFG', 'prix', code, null, {'libelle': libelle, 'état': 'sans prix en vigueur, à valider'});
      final dejaPrevenue = m.collection('notifications').toutes.any((n) => n['type'] == 'prix_a_tarifer' && n['reference'] == code && n['statut'] != 'archive');
      if (!dejaPrevenue) {
        m.collection('notifications').inserer({
          'type': 'prix_a_tarifer',
          // L'alerte « prix manquant » (16/11/2026, §7) va aux rôles qui peuvent MODIFIER « Tarifs et prix », lus dans la matrice par le centre de notifications — jamais un rôle en dur.
          'poste': posteEditeursEcran(ecranTarifsEtPrix),
          'ecran': ecranTarifsEtPrix,
          'destinataire': null,
          'libelle': 'Analyse sans prix à tarifer : $libelle',
          'detail': 'L’analyse « $libelle » ($code) vient d’être créée au catalogue du laboratoire. Elle n’est pas facturable tant que son prix n’est pas arrêté : « Tarifs et prix », onglet Sans prix (proposition, puis Oui).',
          'priorite': 'normale',
          'reference': code,
          'lue': false,
          'creeLe': (horloge ?? DateTime.now)().toUtc().toIso8601String(),
          'statut': 'actif',
        }, prefixe: 'NOT');
      }
      ouverts.add(code);
    }
    return ouverts;
  }

  /// AJ (note de la Direction du 16/11/2026) : la MÈRE amorce les prestations DÉCIDÉES (`tarPrestationsDecidees` : `CERT-APT-2`, « Certificat d'aptitude », 5 000, SOS seule). Le type de pièce
  /// qui la délivre n'est PLUS amorcé (Direction, 25/11/2026 : aucune liste de types en dur ; il est au classeur des types de pièces, rechargé par l'import). Rejouable, n'écrase rien : une prestation déjà au référentiel
  /// n'est ni recréée ni réécrite, `CERT-APT` (7 000) n'est pas touché, aucune facture n'est relue. La ligne de départ qui portait encore `CERT-APT` avec ce libellé et ce prix est
  /// rattachée au nouveau code (le doublon se résout comme par l'arbitrage « deux prestations distinctes »). Rend le nombre de fiches écrites.
  static int amorcerDecisionsDirection(Magasin m, {DateTime Function()? horloge}) {
    final h = lire(m);
    if (h.vide) return 0;
    final a = tarAmorcerDecisions(h, catalogue: m.collection('catalogueTarifs').toutes);
    var n = 0;
    for (final t in a.tarifs) {
      m.collection(tarCollectionTarifs).ajouterSansJournal(t);
      n++;
    }
    for (final v in a.versions) {
      m.collection(tarCollectionVersions).ajouterSansJournal(v);
      n++;
    }
    for (final r in a.rattachements) {
      m.collection(r.collection).mettreAJour(r.id, r.patch, journaliser: false);
      n++;
    }
    if (n > 0) {
      m.journaliser('Prestation décidée par la Direction : amorce', 'CFG', 'prix', tarCodeCertificatAptitude2, null, {
        'prestations': [for (final t in a.tarifs) t['code']].join(', '),
        'lignesRattachées': [for (final r in a.rattachements) r.id].join(', '),
        'source': 'Note de la Direction (section AJ)',
      });
      projeter(m, (horloge ?? m.horloge)());
    }
    return n;
  }

  // --- Les prix EN DOUBLON : l'arbitrage de la Direction (16/11/2026) -------------------------------------------------------------------------------------

  /// Les codes de prestation portés deux fois, aux prix différents, par une liste de départ (`catalogueTarifs`, `actes`) : à arbitrer. La caisse lit, tant que rien n'est arbitré, la première ligne.
  static List<TarDoublonPrix> doublonsPrix(Magasin m) => [
        for (final c in tarListesDeDepart.keys) ...tarDoublonsPrix(c, m.collection(c).toutes),
      ];

  /// « Garder celui-ci » : ARCHIVE les autres lignes du code (RG-14, motif, auteur et date portés sur la fiche, une ligne de journal) ; si le prix gardé n'est pas celui que le référentiel lit, il est
  /// proposé par le circuit ordinaire (date d'effet aujourd'hui, validé en un geste par celui qui arbitre : il détient le geste de décider) AVANT toute archive — un refus du moteur (pièce émise,
  /// proposition en attente…) ne laisse rien d'écrit. La MÈRE seule écrit (famille R) ; un fileul reçoit le refus nommé.
  IssueTarif arbitrerDoublon(TarDoublonPrix d, Object? gardeId, String motif) {
    if (fileul) return IssueTarif(refus: tarRefusFileul());
    final p = d.collection == 'catalogueTarifs' ? h.parGrille[d.code] : h.parActe[d.code];
    final s = p == null ? null : h.instantane(p, aujourdhui);
    final r = tarArbitrerDoublon(d,
        gardeId: gardeId, motif: motif, peutDecider: peutDecider, prixEnVigueurNA: s?.na, prixEnVigueurA: s?.pa, assureEnVigueurMontant: s?.etatAssure == 'montant');
    if (!r.ok) return IssueTarif(refus: RefusTarif(r.code!, r.motif!, r.geste!));
    Map<String, Object?>? version;
    final prix = r.prixAProposer;
    if (prix != null && p != null) {
      final i = proposer(DemandeProposition(
          code: '${p['code']}',
          prixNonAssure: prix['prixNonAssure'],
          prixAssure: prix['prixAssure'],
          etatAssure: '${prix['etatAssure']}',
          dateEffet: aujourdhui,
          motif: 'Arbitrage de la Direction (prix en doublon) : ${motif.trim()}',
          valider: true));
      if (!i.ok) return i;
      version = i.version;
    }
    final col = m.collection(d.collection);
    for (final f in r.aArchiver) {
      col.mettreAJour(f['id'], {'motifArchivage': motif.trim(), 'archivePar': auteur(), 'archiveLe': aujourdhui, 'arbitrageDoublonGarde': r.garde!['id']}, journaliser: false);
      col.archiver(f['id']);
    }
    m.journaliser('Arbitrage d’un prix en doublon', 'CFG', 'prix', d.code, null, {
      'gardé': r.garde!['id'],
      'archivées': [for (final f in r.aArchiver) f['id']].join(', '),
      'par': auteur(),
      'motif': motif.trim().length > 60 ? motif.trim().substring(0, 60) : motif.trim(),
      if (version != null) 'version': version['id'],
    });
    projeter(m, (_horloge)());
    return IssueTarif(version: version);
  }

  // --- La TROISIÈME issue de l'arbitrage : « ce sont deux prestations distinctes » (décision Q18) ------------------------------------------------------

  /// TOUS les codes déjà pris : codes et alias du référentiel (archivés compris), espaces de codes des prestations, lignes des listes de départ (archivées comprises). Un code ne se réutilise jamais.
  static Set<String> codesPris(Magasin m) {
    final h = lire(m);
    final pris = <String>{...h.parCode.keys};
    for (final p in h.tarifs) {
      for (final k in const ['code', 'codeActe', 'codeGrille', 'codeAnalyse']) {
        if (p[k] != null) pris.add('${p[k]}');
      }
      for (final a in (p['codesAlias'] as List? ?? const [])) {
        pris.add('$a');
      }
    }
    for (final c in tarListesDeDepart.keys) {
      for (final f in m.collection(c).toutes) {
        if ('${f['code'] ?? ''}'.isNotEmpty) pris.add('${f['code']}');
      }
    }
    return pris;
  }

  /// La famille (`CERTIFICAT`, `ACTE`…) de la prestation d'un doublon : celle de la ligne de départ, à défaut celle de la prestation que la caisse lit.
  String _familleDe(TarDoublonPrix d) {
    final p = d.collection == 'catalogueTarifs' ? h.parGrille[d.code] : h.parActe[d.code];
    return '${d.candidats.first['famille'] ?? p?['famille'] ?? (d.collection == 'actes' ? 'ACTE' : 'GRILLE')}';
  }

  TarArbitrageDistincts _moteurDistincts(TarDoublonPrix d, String motif, bool peutDecider, Map<Object?, String> codesDemandes) {
    final famille = _familleDe(d);
    final siens = [for (final p in h.tarifs) if (p['statut'] != 'archive' && p['famille'] == famille) p];
    return tarArbitrerDistincts(d,
        motif: motif,
        peutDecider: peutDecider,
        famille: famille,
        codesFamille: [for (final p in siens) '${p['code']}'],
        libellesFamille: [for (final p in siens) '${p['libelle'] ?? p['code']}'],
        codesPris: codesPris(m),
        codesDemandes: codesDemandes,
        // AJ (16/11/2026) : une prestation que la Direction a DÉCIDÉE (CERT-APT-2) et qui est au référentiel : la ligne qui lui correspond s'y rattache, jamais un rang de plus.
        codesDecides: {
          for (final e in tarCodesDecides().entries)
            if (h.parCode[e.value] != null) e.key: e.value
        });
  }

  /// L'APERÇU de ce que le geste ferait (nouveaux codes proposés), sans rien écrire : la modale de confirmation le montre avant le motif.
  List<TarNouvelleIdentite> apercuDistincts(TarDoublonPrix d) {
    final r = _moteurDistincts(d, 'aperçu', true, const {});
    return r.identites;
  }

  /// « Ce sont deux prestations distinctes » : le code reste à la ligne que la caisse lit ; chaque autre ligne reçoit un NOUVEL identifiant (convention de la famille, jamais réutilisé), sa prestation
  /// est ouverte au référentiel avec le prix PROPRE de la ligne comme version PROPOSÉE (« proposition à valider » : la Direction la décide par le circuit ordinaire, jamais validée ici). Aucun prix
  /// en vigueur ne change, aucune pièce émise n'est réécrite, rien n'est archivé. La MÈRE écrit ; un FILEUL DÉPOSE la demande (`propositionsTarif`, genre `distincts`) et la mère l'applique en
  /// refaisant les mêmes contrôles sous le rôle de l'auteur. [codesDemandes] : un code que l'appelant impose pour une ligne (refusé s'il est déjà pris).
  IssueTarif arbitrerDistincts(TarDoublonPrix d, String motif, {Map<Object?, String> codesDemandes = const {}}) {
    final controle = _moteurDistincts(d, motif, peutDecider, codesDemandes);
    if (!controle.ok) return IssueTarif(refus: controle.refus);
    if (fileul) {
      final dem = _deposer('distincts', {
        'code': d.code,
        'collection': d.collection,
        'motif': motif.trim(),
        if (codesDemandes.isNotEmpty) 'codesDemandes': {for (final e in codesDemandes.entries) '${e.key}': e.value},
      });
      return IssueTarif(demande: dem);
    }
    final refus = _ecrireDistincts(contexte(), d, motif, codesDemandes);
    return IssueTarif(refus: refus);
  }

  /// L'écriture (mère seule, rejouable : un doublon déjà résolu se refuse en le nommant). Rend le refus nommé, ou `null`.
  RefusTarif? _ecrireDistincts(ContexteTarif cx, TarDoublonPrix d, String motif, Map<Object?, String> codesDemandes) {
    // Le doublon est RELU : entre le dépôt et l'application, il peut avoir été résolu.
    final reste = doublonsPrix(m).where((x) => x.cle == d.cle).firstOrNull;
    if (reste == null) {
      return RefusTarif('DOUBLON_RESOLU', 'le code « ${d.code} » n’est plus porté deux fois à des prix différents : rien à distinguer', 'Rien à faire : le doublon est déjà résolu.');
    }
    final r = _moteurDistincts(reste, motif, cx.peutDecider, codesDemandes);
    if (!r.ok) return r.refus;
    final col = m.collection(d.collection);
    final ecrits = <String>[];
    for (final i in r.identites) {
      if (i.prestationDecidee) {
        // La prestation existe déjà, décidée par la Direction avec son prix : la ligne de départ s'y rattache, sans création ni proposition.
        col.mettreAJour(i.ficheId, {
          'code': i.nouveauCode,
          'codeAnterieur': i.ancienCode,
          'motifDistinct': motif.trim(),
          'distinctDe': i.ancienCode,
          'distinctPar': cx.auteur,
          'distinctLe': aujourdhui,
        }, journaliser: false);
        ecrits.add('${i.ancienCode} vers ${i.nouveauCode} (prestation décidée)');
        continue;
      }
      final creation = <String, Object?>{
        'libelle': i.libelle,
        'famille': i.famille,
        if (i.secteur != null && i.secteur!.isNotEmpty) 'secteur': i.secteur,
        'source': 'Prestation distincte de « ${i.ancienCode} » (arbitrage de la Direction, décision Q18) : code proposé, à valider',
      };
      final marques = <String, Object?>{
        'distinctDe': i.ancienCode,
        'propositionAValider': true,
        'distinctPar': cx.auteur,
        'distinctLe': aujourdhui,
      };
      if (i.prixNonAssure == null) {
        // Aucun prix propre : la prestation naît SANS prix (« prix à définir »), jamais à zéro ; elle rejoint l'onglet « Sans prix ».
        final famille = i.famille;
        m.collection(tarCollectionTarifs).inserer({
          'id': i.nouveauCode,
          'code': i.nouveauCode,
          'libelle': i.libelle,
          'famille': famille,
          'statut': 'actif',
          if (famille == 'ACTE' || famille == 'HOSPITALISATION') 'codeActe': i.nouveauCode else if (famille == 'LABO') 'codeAnalyse': i.nouveauCode else 'codeGrille': i.nouveauCode,
          if (i.secteur != null && i.secteur!.isNotEmpty) 'secteur': i.secteur,
          if (i.assurable != null) 'assurable': i.assurable,
          'source': creation['source'],
          ...marques,
        });
      } else {
        final prop = tarProposer(
            cx,
            DemandeProposition(
                code: i.nouveauCode,
                prixNonAssure: i.prixNonAssure,
                prixAssure: i.prixAssure,
                etatAssure: i.etatAssure,
                dateEffet: aujourdhui,
                motif: 'Prestation distincte de ${i.ancienCode} : prix propre de la ligne « ${i.libelle} », à valider (${motif.trim()})',
                creation: creation,
                assurable: i.assurable));
        if (!prop.ok) return prop.refus;
        prop.valeur!.identite!.addAll(marques);
        _ecrireProposition(prop.valeur!);
      }
      col.mettreAJour(i.ficheId, {
        'code': i.nouveauCode,
        'codeAnterieur': i.ancienCode,
        'motifDistinct': motif.trim(),
        ...marques,
      }, journaliser: false);
      ecrits.add('${i.ancienCode} vers ${i.nouveauCode}');
    }
    m.journaliser('Arbitrage d’un prix en doublon : deux prestations distinctes', 'CFG', 'prix', d.code, null, {
      'gardé': r.gardeId,
      'nouveaux': ecrits.join(', '),
      'par': cx.auteur,
      'motif': motif.trim().length > 60 ? motif.trim().substring(0, 60) : motif.trim(),
    });
    projeter(m, _horloge());
    return null;
  }

  /// Les prestations NÉES de cette issue et qui attendent la Direction : celles dont une version est `propose` (le Oui ou le Non reste à rendre) et celles restées sans aucun prix. Visible au centre
  /// des validations. Une fois la version décidée (Oui : en vigueur ; Non : refusée), la prestation quitte la liste ; le marquage reste sur sa fiche (traçabilité).
  static List<({Map<String, Object?> prestation, String etat, Map<String, Object?>? version})> distinctsAValider(Magasin m) {
    final h = lire(m);
    final out = <({Map<String, Object?> prestation, String etat, Map<String, Object?>? version})>[];
    for (final p in h.tarifs) {
      if (p['statut'] == 'archive' || p['distinctDe'] == null) continue;
      final vs = h.versionsDe('${p['code']}');
      if (vs.any((v) => v['statut'] == 'valide')) continue;
      final enAttente = vs.where((v) => v['statut'] == 'propose').lastOrNull;
      if (enAttente != null) {
        out.add((prestation: p, etat: 'propose', version: enAttente));
      } else {
        out.add((prestation: p, etat: 'sans_prix', version: null));
      }
    }
    return out;
  }

  /// Le prix d'achat (et le prix de vente DÉRIVÉ, RG-02) d'un produit à la date de la PIÈCE : jamais la fiche, jamais l'horloge au moment du calcul. Un prix absent n'est pas zéro.
  static PrixProduit prixProduit(Magasin m, Map<String, Object?> produit, {required DateTime aujourdhui, Object? date}) => tarPrixProduit(lire(m), produit, date, aujourdhui: tarIso(aujourdhui));

  /// Les articles « à valoriser » aujourd'hui : source UNIQUE de la liste, de l'indicateur et de l'alerte.
  static List<({Map<String, Object?> produit, bool enAttente})> produitsAValoriser(Magasin m, {required DateTime aujourdhui}) =>
      tarProduitsAValoriser(lire(m), m.collection('produits').toutes, tarIso(aujourdhui));

  // --- Décider ----------------------------------------------------------------------------------------------------------------------------------------

  /// Décide une proposition (Oui ou Non, motif obligatoire au Non). Sur un FILEUL : dépôt d'une demande de décision, appliquée par la mère sous le rôle de son auteur.
  IssueTarif decider(String versionId, String decision, {String? motif, String? dateEffet}) {
    if (fileul) {
      final r = tarDecider(contexte(pourFileul: false), versionId, decision, motif: motif, dateEffet: dateEffet);
      if (!r.ok) return IssueTarif(refus: r.refus);
      // Décision AD : un « Oui » fait sur un poste rattaché est une PROPOSITION (même de la Direction) ; un « Non » reste une décision motivée appliquée par la mère sous le rôle de son auteur.
      final oui = decision == 'oui';
      final dem = _deposer(oui ? genreAvisOui : 'decision', {'versionId': versionId, 'decision': decision, if (motif != null && motif.isNotEmpty) 'motifDecision': motif, if (dateEffet != null) 'dateEffet': dateEffet});
      return IssueTarif(demande: dem, version: r.valeur!.version, proposition: oui);
    }
    final r = tarDecider(contexte(), versionId, decision, motif: motif, dateEffet: dateEffet);
    if (!r.ok) return IssueTarif(refus: r.refus);
    appliquerDecision(r.valeur!);
    return IssueTarif(version: r.valeur!.version);
  }

  /// VALIDER À DISTANCE (décision AD du 23/11/2026) : sur un poste rattaché, le détenteur du geste réservé [gesteValiderADistance] (la Direction d'origine) DÉPOSE une décision SIGNÉE (auteur, rôle,
  /// date, motif obligatoire, empreinte) que la MÈRE applique sous le rôle de l'auteur, après avoir contrôlé ce droit chez elle. Même contrôle de la décision qu'au « Oui » (le moteur la
  /// refait). Sans le droit : refus nommé, rien n'est déposé. Sur la mère, le geste n'a pas lieu d'être : elle décide directement.
  IssueTarif validerADistance(String versionId, {required String decision, required String motif, String? dateEffet}) {
    if (!fileul) {
      return const IssueTarif(refus: RefusTarif('VALIDATION_A_DISTANCE_INUTILE', 'ce poste est la mère : elle décide directement', 'Utiliser « Oui » ou « Non » à « Tarifs et prix ».'));
    }
    if (!gestes.peut(role, gesteValiderADistance)) {
      return const IssueTarif(refus: RefusTarif(CodeDecisionSignee.reservee, 'votre profil n’a pas le droit de valider à distance (décision signée)', 'Demander ce droit à l’administrateur (« Rôles & permissions »), ou décider depuis le poste mère.'));
    }
    final r = tarDecider(contexte(pourFileul: false), versionId, decision, motif: motif, dateEffet: dateEffet);
    if (!r.ok) return IssueTarif(refus: r.refus);
    final sig = decisionSigneeComposer(objet: 'prix:$versionId', decision: decision, auteur: auteur(), role: role, le: _horloge().toUtc().toIso8601String(), motif: motif);
    if (sig.refus != null) return IssueTarif(refus: RefusTarif(sig.refus!.code, sig.refus!.motif, sig.refus!.geste));
    final dem = _deposer(genreDecisionSignee, {'versionId': versionId, 'decision': decision, 'motifDecision': motif.trim(), if (dateEffet != null) 'dateEffet': dateEffet, ...sig.champs!});
    return IssueTarif(demande: dem, version: r.valeur!.version);
  }

  /// Écrit une décision recevable (la mère seulement) : une ligne de journal par transition, le correctif de la version, le retour à l'auteur, le marquage levé.
  void appliquerDecision(DecisionTarif d) {
    final v = h.versions.firstWhere((x) => x['id'] == d.versionId);
    m.journaliser('Changement de prix : ${d.journalAction}', 'CFG', 'prix', '${v['code']}', null, d.journalExtra);
    m.collection(tarCollectionVersions).mettreAJour(d.versionId, d.patch, journaliser: false);
    final n = d.notification;
    if (n != null) _notifier(n);
    if (d.leverMarquage) _apresDecision('${v['code']}', '${d.patch['decidePar']}', '${d.patch['roleDecision']}');
  }

  /// Retire une proposition en attente (l'auteur, ou un profil qui décide) : elle reste lisible (RG-14). La décision d'un fileul n'est pas un retrait : un fileul
  /// retire par une demande.
  IssueTarif retirer(String versionId, String? motif) {
    if (fileul) {
      final r = tarRetirer(contexte(pourFileul: false), versionId, motif);
      if (!r.ok) return IssueTarif(refus: r.refus);
      return IssueTarif(demande: _deposer('retrait', {'versionId': versionId, if (motif != null && motif.isNotEmpty) 'motifDecision': motif}));
    }
    final r = tarRetirer(contexte(), versionId, motif);
    if (!r.ok) return IssueTarif(refus: r.refus);
    appliquerDecision(r.valeur!);
    return IssueTarif(version: r.valeur!.version);
  }

  /// « Oui à tout », ENCADRÉ : jamais sans la comparaison affichée, jamais sans le droit ; chaque ligne passe par la décision ordinaire. Un fileul dépose UNE demande
  /// par ligne que la mère décide (chacune refait ses contrôles). Une seule ligne de journal pour le geste.
  IssueTarif deciderTous({required bool comparaisonAffichee, List<String>? ids, String? dateEffet, double? seuil}) {
    if (fileul) {
      final r = tarDeciderTous(() => contexte(pourFileul: false), comparaisonAffichee: comparaisonAffichee, appliquer: (_) {}, ids: const []);
      if (!r.ok) return IssueTarif(refus: r.refus);
      final liste = ids ?? [for (final v in h.versions) if (v['statut'] == 'propose') '${v['id']}'];
      final deposees = <Map<String, Object?>>[];
      for (final id in liste) {
        deposees.add(_deposer(genreAvisOui, {'versionId': id, 'decision': 'oui', 'lot': 'oui-a-tout', if (dateEffet != null) 'dateEffet': dateEffet}));
      }
      return IssueTarif(rapport: DecisionEnBloc(acceptees: [for (final d in deposees) {'id': d['versionId'], 'demande': d['id']}], refusees: const [], exclues: const []), proposition: true);
    }
    final r = tarDeciderTous(() => contexte(), comparaisonAffichee: comparaisonAffichee, appliquer: appliquerDecision, ids: ids, dateEffet: dateEffet, seuil: seuil ?? seuilVariation());
    if (!r.ok) return IssueTarif(refus: r.refus);
    final b = r.valeur!;
    m.journaliser('Changement de prix : Oui à tout', 'CFG', 'prix', 'lot', null, {'oui': b.acceptees.length, 'refus': b.refusees.length, 'exclus': b.exclues.length, 'role': role});
    return IssueTarif(rapport: b);
  }

  /// « Valider les prix provisoires » (validation EN LOT, Direction, 21/11/2026) : une BOUCLE sur « Valider le prix provisoire » : pour chaque code coché, la même proposition
  /// confirmée en l'état (une version et une ligne de journal PAR prix, rien d'écrasé ; le moteur refait tous ses contrôles). Aucune écriture à côté du moteur : le secteur se pose par
  /// [poserSecteur] seulement après l'acceptation du moteur. Un fileul dépose une demande par prix. Une ligne de journal de plus résume le lot (mère).
  ResultatTarif<LotProvisoires> validerProvisoiresEnLot({
    required List<String> codes,
    required String? motif,
    required String jour,
    String? secteurSaisi,
    required void Function(String code, String secteur) poserSecteur,
  }) {
    final r = tarValiderProvisoiresEnLot(
      peutDecider: peutDecider,
      codes: codes,
      motif: motif,
      secteurSaisi: secteurSaisi,
      secteurDe: (code) => '${lire(m).parCode[code]?['secteur'] ?? ''}',
      valider: (code, secteur, motifLigne) {
        final h = lire(m);
        final p = h.parCode[code];
        final s = p == null ? null : h.instantane(p, jour);
        if (p == null || s == null || s.na == null) {
          return const RefusTarif('PRIX_ABSENT', 'Cette prestation n’a pas de prix en vigueur : il n’y a rien à confirmer.', 'Utiliser « Tarifer » ou « Proposer un changement » pour fixer son premier prix.');
        }
        final i = proposer(DemandeProposition(
            code: code,
            prixNonAssure: s.na,
            etatAssure: s.etatAssure,
            prixAssure: s.pa,
            dateEffet: jour,
            motif: motifLigne,
            valider: true,
            confirmerProvisoire: true));
        if (!i.ok) return i.refus;
        if (!i.depose) poserSecteur(code, secteur);
        return null;
      },
    );
    if (r.ok && !fileul) {
      final b = r.valeur!;
      m.journaliser('Validation en lot des prix provisoires', 'CFG', 'prix', 'lot', null,
          {'valides': b.valides.length, 'refuses': b.refuses.length, 'motif': (motif ?? '').trim(), 'role': role});
    }
    return r;
  }

  /// Le seuil de variation signalée, lu de la base (`reglages`) : AUCUNE valeur par défaut (aucun document ne la fixe).
  double? seuilVariation() => tarSeuilVariation(m.collection('reglages').parId(tarCleSeuilVariation)?['valeur']);

  // --- La demande d'un fileul (famille B) --------------------------------------------------------------------------------------------------------------

  Map<String, Object?> _deposer(String genre, Map<String, Object?> contenu) {
    final col = m.collection(tarCollectionDemandes);
    final id = 'DT$etiquette${_horloge().microsecondsSinceEpoch}${col.toutes.length}';
    final fiche = {
      'id': id,
      'statut': 'actif',
      'genre': genre,
      'etat': 'deposee',
      'demandePar': auteur(),
      'demandeRole': role,
      'demandeLe': aujourdhui,
      // AI (16/11/2026) : le COMPTE qui signe (vérifié par la mère avant de rejouer), l'instant exact du geste (âge de la décision en attente) et le poste qui dépose.
      if (m.compteSignataire != null) champCompteDecision: m.compteSignataire,
      'demandeInstant': _horloge().toUtc().toIso8601String(),
      'demandePoste': etiquette,
      ...contenu,
    };
    m.journaliser('Changement de prix : demande déposée à la mère ($genre)', 'CFG', 'prix', '${contenu['code'] ?? contenu['versionId'] ?? ''}', null, {'role': role});
    col.inserer(fiche);
    return fiche;
  }

  /// MÈRE : applique les demandes déposées par les fileuls. Chacune refait les MÊMES contrôles sous le rôle et le nom de son auteur (un bouton absent sur le fileul
  /// ne protège rien) ; le verdict est écrit sur la demande et revient au fileul par le pont. Rend le nombre de demandes traitées.
  ///
  /// AI (16/11/2026) : [verifierCompte] (la mère en production, `ApplicateurDemandesTarif`) vérifie le compte inscrit sur la demande AVANT de la rejouer ; un refus nommé est écrit
  /// comme verdict (code stable : `COMPTE_NON_INSCRIT`, `COMPTE_INCONNU`, `COMPTE_ROLE_DIFFERENT`, `COMPTE_ARCHIVE`), rien n'est appliqué.
  int appliquerDemandes({RefusCompte? Function(Map<String, Object?> demande)? verifierCompte}) {
    if (fileul) return 0;
    var n = 0;
    final col = m.collection(tarCollectionDemandes);
    final enAttente = [for (final d in col.toutes) if (d['etat'] == 'deposee') d]
      ..sort((a, b) => '${a['demandeLe']}${a['id']}'.compareTo('${b['demandeLe']}${b['id']}'));
    for (final d in enAttente) {
      final rc = verifierCompte?.call(d);
      if (rc != null) {
        col.mettreAJour(d['id'], {
          'etat': 'refusee',
          'traiteLe': aujourdhui,
          'traitePar': auteur(),
          'signeLe': d['demandeInstant'] ?? d['demandeLe'],
          'resultatCode': rc.code,
          'resultatMotif': rc.motif,
          'resultatGeste': rc.geste,
        }, journaliser: false);
        m.journaliser('Demande de prix refusée par la mère (compte signataire)', 'CFG', 'prix', '${d['code'] ?? d['versionId'] ?? ''}', null,
            {'par': d['demandePar'], 'rôle': d['demandeRole'], 'compte': d[champCompteDecision] ?? '—', 'code': rc.code});
        n++;
        continue;
      }
      final role = '${d['demandeRole']}', par = '${d['demandePar']}';
      // RG-02 l'emporte : la version au PAMP d'un médicament reçue d'un fileul est jugée comme si la proposition en attente de ce produit était close (elle l'est si la version passe).
      final pampDemande = d['genre'] == 'propositionProduit' &&
          d['pampReception'] == true &&
          m.collection('produits').toutes.any((x) => '${x['code']}' == '${d['code']}' && x['categorie'] == tarCategorieSansMarge);
      final attentesPamp = pampDemande ? _attentes('${d['code']}') : const <Map<String, Object?>>[];
      final cx = contexte(pourRole: role, pourAuteur: par, pourFileul: false, reception: d['reception'] == true, referentiel: _sansAttentes(attentesPamp));
      RefusTarif? refus;
      Object? versionId;
      switch ('${d['genre']}') {
        case 'proposition':
          final dem = DemandeProposition(
            code: '${d['code']}',
            prixNonAssure: d['prixNonAssure'],
            prixAssure: d['prixAssure'],
            etatAssure: d['etatAssure'] as String?,
            dateEffet: d['dateEffet'] as String?,
            motif: d['motif'] as String?,
            datePassee: d['datePassee'] == true,
            valider: d['valider'] == true,
            confirmerProvisoire: d['confirmerProvisoire'] == true,
            creation: (d['creation'] as Map?)?.cast<String, Object?>(),
            assurable: d['assurable'],
          );
          final r = tarProposer(cx, dem);
          if (r.ok) {
            versionId = _ecrireProposition(r.valeur!)['id'];
          } else {
            refus = r.refus;
          }
        case 'propositionProduit':
          final r = tarProposerProduit(
              cx,
              DemandeProduit(
                code: '${d['code']}',
                prixAchat: d['prixAchat'],
                prixVente: d['prixVente'],
                dateEffet: d['dateEffet'] as String?,
                motif: d['motif'] as String?,
                datePassee: d['datePassee'] == true,
                valider: d['valider'] == true,
                source: d['source'] as String?,
                importJeu: d['importJeu'] as String?,
                importLot: d['importLot'] as String?,
                reception: d['reception'] == true,
              ),
              produits: m.collection('produits').toutes);
          // RG-02, ZÉRO DÉCALAGE : la réception validée chez un fileul d'un article cédé au prix d'achat pose ici sa version au PAMP, validée par la règle (jamais une proposition à
          // attendre). La mère le revérifie sur SA fiche : seul un article de la catégorie sans marge y a droit ; sinon la demande reste une proposition ordinaire.
          final pampRecu = pampDemande;
          if (r.ok && pampRecu) _clorePourPamp(attentesPamp, '${d['referenceReception'] ?? d['source'] ?? ''}', par: par, roleDecision: role);
          if (r.ok) {
            versionId = (pampRecu
                ? _ecrireVersionPamp(r.valeur!, motif: '${d['motif'] ?? ''}', source: '${d['source'] ?? ''}')
                : _ecrireProposition(r.valeur!))['id'];
          } else {
            refus = r.refus;
          }
        case 'distincts':
          final cible = doublonsPrix(m).where((x) => x.cle == '${d['collection']}/${d['code']}').firstOrNull;
          if (cible == null) {
            refus = RefusTarif('DOUBLON_RESOLU', 'le code « ${d['code']} » n’est plus porté deux fois à des prix différents : rien à distinguer', 'Rien à faire : le doublon est déjà résolu.');
          } else {
            refus = _ecrireDistincts(cx, cible, '${d['motif'] ?? ''}', {for (final e in ((d['codesDemandes'] as Map?) ?? const {}).entries) '${e.key}': '${e.value}'});
          }
        case 'decision':
          final r = tarDecider(cx, '${d['versionId']}', '${d['decision']}', motif: d['motifDecision'] as String?, dateEffet: d['dateEffet'] as String?);
          if (r.ok) {
            appliquerDecision(r.valeur!);
            versionId = d['versionId'];
          } else {
            refus = r.refus;
          }
        case genreAvisOui:
          // Décision AD : le « Oui » d'un poste rattaché est une PROPOSITION. La mère refait les contrôles sous le rôle de l'auteur (version encore en attente, droit de décider), enregistre l'avis
          // sur la demande et n'écrit AUCUNE décision : la DAF ou la Direction décide sur la mère.
          final r = tarDecider(cx, '${d['versionId']}', 'oui', motif: d['motifDecision'] as String?, dateEffet: d['dateEffet'] as String?);
          if (r.ok) {
            versionId = d['versionId'];
            m.journaliser('Changement de prix : Oui reçu d’un poste rattaché (proposition)', 'CFG', 'prix', '${r.valeur!.version['code']}', null, {'par': par, 'rôle': role});
          } else {
            refus = r.refus;
          }
        case genreDecisionSignee:
          // Décision AD : la décision SIGNÉE. Le droit réservé est contrôlé ICI, dans la matrice de la mère (jamais sur la parole du poste) ; sans lui, refus nommé et RIEN n'est écrit.
          final refusSignature = decisionSigneeControler(d, peutADistance: gestes.peut(role, gesteValiderADistance));
          if (refusSignature != null) {
            refus = RefusTarif(refusSignature.code, refusSignature.motif, refusSignature.geste);
            break;
          }
          final r = tarDecider(cx, '${d['versionId']}', '${d['decision']}', motif: d['motifDecision'] as String?, dateEffet: d['dateEffet'] as String?);
          if (r.ok) {
            appliquerDecision(r.valeur!);
            m.journaliser('Changement de prix : décision signée à distance appliquée par la mère', 'CFG', 'prix', '${r.valeur!.version['code']}', null,
                {'par': par, 'rôle': role, 'signeeLe': d['signeeLe'], 'empreinte': '${d['signeeEmpreinte']}'.substring(0, 16)});
            versionId = d['versionId'];
          } else {
            refus = r.refus;
          }
        case 'retrait':
          final r = tarRetirer(cx, '${d['versionId']}', d['motifDecision'] as String?);
          if (r.ok) {
            appliquerDecision(r.valeur!);
            versionId = d['versionId'];
          } else {
            refus = r.refus;
          }
        default:
          refus = const RefusTarif('GENRE_INCONNU', 'Demande de prix d’un genre inconnu.', 'La refaire depuis « Tarifs et prix ».');
      }
      col.mettreAJour(d['id'], {
        'etat': refus == null ? 'appliquee' : 'refusee',
        'traiteLe': aujourdhui,
        'traitePar': auteur(),
        // AI : la date de SIGNATURE (le geste au fileul) et, à côté, la date d'APPLICATION par la mère.
        'signeLe': d['demandeInstant'] ?? d['demandeLe'],
        if (refus == null) 'appliqueLe': _horloge().toUtc().toIso8601String(),
        if (versionId != null) 'versionId': versionId,
        if (refus != null) ...{'resultatCode': refus.code, 'resultatMotif': refus.motif, 'resultatGeste': refus.geste},
      }, journaliser: false);
      n++;
    }
    return n;
  }

  // --- Après une décision : le marquage « tarif d'attente » levé, la projection refaite -----------------------------------------------------------------

  void _apresDecision(String code, String qui, String roleDecideur) {
    final p = h.parCode[code];
    if (p != null) {
      for (final x in [('actes', p['codeActe']), ('analyses', p['codeAnalyse'])]) {
        if (x.$2 == null) continue;
        final fiche = m.collection(x.$1).actives.where((f) => f['code'] == x.$2).firstOrNull;
        if (fiche == null) continue;
        List<Fiche> lire(String nom) => m.collection(nom).toutes;
        final e = valEtatValidation(x.$1, '${fiche['id']}', lire, libelles);
        if (e != null && e.enAttente) {
          final v = valValiderReferentiel(x.$1, '${fiche['id']}', role: roleDecideur, acteur: qui, maintenant: _horloge(), lire: lire, libelles: libelles);
          if (v.ok) {
            final col = m.collection(v.collection!);
            if (v.creation != null) {
              col.ajouterSansJournal(v.creation!);
            } else {
              col.mettreAJour(v.collection == valCollectionValidations ? 'VRF-${v.id}' : '${v.id}', v.patch, journaliser: false);
            }
            final j = v.journal!;
            m.journaliser(j.action, j.module, j.entite, j.reference, j.avant, j.apres);
          }
        }
      }
    }
    for (final (id, patch) in tarLeverProvisoire(h, code, qui: qui, jour: aujourdhui)) {
      m.collection(tarCollectionVersions).mettreAJour(id, patch, journaliser: false);
    }
    projeter(m, _horloge());
  }

  // --- La durée de validité d'une pro-forma (réglage en base, défaut 30 jours « à valider ») --------------------------------------------------------------

  int validiteProformaJours() => tarValiditeProformaJours(m.collection('reglages').parId(tarCleValiditeProforma)?['valeur']);

  ResultatTarif<({int jours, int avant})> definirValiditeProforma(Object? jours, {String? motif}) {
    final r = tarDefinirValiditeProforma(contexte(), jours, reglageActuel: m.collection('reglages').parId(tarCleValiditeProforma)?['valeur']);
    if (!r.ok) return r;
    final col = m.collection('reglages');
    m.journaliser('Validité d’une pro-forma', 'CFG', 'reglage', tarCleValiditeProforma, {'jours': r.valeur!.avant}, {'jours': r.valeur!.jours, 'motif': motif});
    if (col.parId(tarCleValiditeProforma) != null) {
      col.mettreAJour(tarCleValiditeProforma, {'valeur': r.valeur!.jours}, journaliser: false);
    } else {
      col.ajouterSansJournal({'id': tarCleValiditeProforma, 'statut': 'actif', 'valeur': r.valeur!.jours});
    }
    return r;
  }

  /// L'écart d'une pro-forma à la conversion (le prix tenu dans la durée de validité, le prix du jour au-delà) ; n'écrit aucune pièce.
  ResultatTarif<Map<String, Object?>> ecartProforma(Object? factureId, {String? dateConversion}) {
    final f = m.collection('factures').toutes.where((x) => x['id'] == factureId).firstOrNull;
    final patient = f == null ? null : m.collection('patients').toutes.where((p) => p['code'] == f['patientCode']).firstOrNull;
    return tarEcartProforma(f,
        referentiel: h,
        pieces: pieces(m),
        aujourdhui: aujourdhui,
        validiteJours: validiteProformaJours(),
        assureA: (jour) => patient != null && carteValide(patient, m.collection('couverturesAssurance').toutes, jour),
        dateConversion: dateConversion);
  }

  // --- La projection de lecture et sa garde de parité -----------------------------------------------------------------------------------------------------

  static final Expando<String> _dernierJour = Expando('tarifs:jour');

  /// Reconstruit `actes`, `analyses` et `catalogueTarifs` depuis le référentiel, au prix en vigueur AUJOURD'HUI : seuls les champs de prix, sans ligne de journal (rien
  /// n'est « modifié » au sens métier). Rend le nombre de fiches touchées. Idempotent.
  static int projeter(Magasin m, DateTime maintenant) {
    final h = lire(m);
    if (h.vide) return 0;
    final j = tarIso(maintenant);
    final c = tarProjection(h, j,
        actes: m.collection('actes').toutes, analyses: m.collection('analyses').toutes, catalogue: m.collection('catalogueTarifs').toutes, avecCreations: true);
    var n = 0;
    for (final x in c) {
      final col = m.collection(x.collection);
      if (x.creation != null) {
        col.ajouterSansJournal(x.creation!);
      } else {
        final f = col.parId(x.id);
        if (f == null) continue;
        col.appliquerDistante({...f, ...x.patch});
      }
      n++;
    }
    n += projeterProduits(m, maintenant);
    _dernierJour[m] = j;
    return n;
  }

  /// La fiche `produits` de chaque article doté d'un prix versionné dit le prix EN VIGUEUR AUJOURD'HUI (une version datée de demain prend effet à sa date, au prochain démarrage ou à la décision
  /// suivante) : seuls les champs de prix qui diffèrent, jamais un prix absent (la fiche garde son marquage « à valoriser »). Rend le nombre de fiches corrigées.
  static int projeterProduits(Magasin m, DateTime maintenant) {
    final h = lire(m);
    if (h.vide) return 0;
    final j = tarIso(maintenant);
    var n = 0;
    for (final fiche in m.collection('produits').actives) {
      final p = h.parCode['${fiche['code']}'];
      if (p == null || p['famille'] != tarFamilleProduit) continue;
      final s = h.instantane(p, j);
      if (s == null) continue;
      final c = tarCorrectifProduit(fiche, s);
      if (c == null) continue;
      m.collection('produits').appliquerDistante({...fiche, ...c});
      n++;
    }
    return n;
  }

  /// Le changement de jour sans tâche de minuit : à appeler à l'ouverture d'un écran ; ne fait rien si la projection de ce jour est déjà faite. AJ (16/11/2026) : appelé AUSSI
  /// sur un FILEUL (coque, applicateur de configuration) : les listes de prix affichées (actes, analyses, catalogue) passent au prix du jour même quand la mère est coupée. Les prix
  /// des PIÈCES restent lus à la date de la pièce (accesseur daté) : la projection ne touche que les listes de lecture.
  static int projeterSiNouveauJour(Magasin m, DateTime maintenant) => _dernierJour[m] == tarIso(maintenant) ? 0 : projeter(m, maintenant);

  /// Les trois listes de LECTURE que la projection tient au prix du jour.
  static const Set<String> collectionsProjetees = {'actes', 'analyses', 'catalogueTarifs'};

  /// AJ (16/11/2026) : une fiche de liste de prix REÇUE de la mère par un fileul, ramenée au prix EN VIGUEUR AUJOURD'HUI selon le référentiel que le fileul détient (seuls les champs
  /// de prix ; le reste est celui de la mère). Sans cela, la mère coupée (ou pas encore passée au jour) renverrait au fileul les prix de la veille, qui effaceraient sa projection
  /// du jour à chaque tour de synchronisation. Une fiche archivée, hors des trois listes, ou seconde ligne active d'un même code (doublon non arbitré : seule la première reflète
  /// le référentiel) est rendue telle quelle.
  static Map<String, Object?> auPrixDuJour(Magasin m, String collection, Map<String, Object?> f, DateTime maintenant) {
    if (!collectionsProjetees.contains(collection) || f['statut'] == 'archive') return f;
    final h = lire(m);
    if (h.vide) return f;
    final locales = m.collection(collection).toutes;
    final rang = locales.indexWhere((x) => x['id'] == f['id']);
    final avant = rang < 0 ? locales : locales.sublist(0, rang);
    if (avant.any((x) => x['statut'] != 'archive' && x['id'] != f['id'] && '${x['code']}' == '${f['code']}')) return f;
    final c = tarProjection(h, tarIso(maintenant),
        actes: collection == 'actes' ? [f] : const [], analyses: collection == 'analyses' ? [f] : const [], catalogue: collection == 'catalogueTarifs' ? [f] : const []);
    return c.isEmpty ? f : {...f, ...c.first.patch};
  }

  /// La GARDE DE PARITÉ : chaque fiche des trois collections de lecture doit dire ce que le référentiel dit aujourd'hui. Un écart est une ERREUR nommée, jamais un
  /// affichage différent. Rend la liste des écarts (vide quand tout concorde).
  static List<Map<String, Object?>> parites(Magasin m, DateTime maintenant) {
    final h = lire(m);
    if (h.vide) return const [];
    final c = tarProjection(h, tarIso(maintenant),
        actes: m.collection('actes').toutes, analyses: m.collection('analyses').toutes, catalogue: m.collection('catalogueTarifs').toutes);
    return [
      for (final x in c) {'collection': x.collection, 'id': x.id, 'ecart': x.patch}
    ];
  }

  // --- La reprise d'un magasin d'AVANT le référentiel ------------------------------------------------------------------------------------------------------

  /// Un poste qui avait enregistré ses actes avant l'arrivée du référentiel (collection `actes` relue du disque, aucune collection `tarifs`) : le prix FACTURÉ aujourd'hui
  /// est celui de la collection `actes` (la caisse la lisait), il devient la version 1 ; le prix des analyses et de la grille est celui du jeu livré. Les éditions faites
  /// à `catalogueTarifs` (que personne ne lisait) sont LISTÉES, jamais appliquées. Journalisée une fois ; ne fait rien sur un magasin qui porte déjà le référentiel.
  /// Rend la migration (ou `null`). La projection est ensuite refaite par la MÈRE seulement.
  static MigrationTarifs? reprendre(Magasin m, {DateTime Function()? horloge, bool fileul = false}) {
    MigrationTarifs? mg;
    final lues = m.collectionsLuesDuDisque;
    if (lues.contains('actes') && !lues.contains(tarCollectionTarifs)) {
      mg = tarMigrer(
          actes: m.collection('actes').toutes,
          grille: m.jeuDOrigine('catalogueTarifs'),
          analyses: m.referentiel('analyses'),
          catalogue: m.collection('catalogueTarifs').toutes);
      m.collection(tarCollectionTarifs).remplacerContenu(mg.tarifs);
      m.collection(tarCollectionVersions).remplacerContenu(mg.versions);
      final reels = [for (final e in mg.ecarts) if (const {'acte-grille', 'catalogue-grille', 'catalogue-inconnu'}.contains(e['type'])) e];
      m.journaliser('Reprise des prix (magasin d’avant le référentiel)', 'CFG', 'prix', 'migration', null,
          {'prestations': mg.tarifs.length, 'versions': mg.versions.length, 'ecartsListes': reels.length});
    }
    if (!fileul) projeter(m, (horloge ?? DateTime.now)());
    return mg;
  }

  /// Une notification s'adresse à un POSTE, non à une personne (la même fiche que `PR.notifier`).
  void _notifier(Map<String, Object?> o) {
    m.collection('notifications').inserer({
      'type': o['type'],
      'poste': o['poste'] ?? 'tous',
      'destinataire': o['destinataire'],
      'libelle': o['libelle'],
      'detail': o['detail'],
      'priorite': o['priorite'] ?? 'normale',
      'reference': o['reference'],
      'lue': false,
      'creeLe': _horloge().toUtc().toIso8601String(),
    }, prefixe: 'NOT');
  }
}
