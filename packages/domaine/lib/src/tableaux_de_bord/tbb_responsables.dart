import '../assurances/ass_regles.dart';
import '../comptabilite/tiers_payeurs.dart';
import '../format/format_fr.dart';
import '../format/js.dart' show nombreOuZero;
import '../imagerie/img_demandes_etats.dart';
import '../mecef/facture_tiers_payeur.dart' show typeFactureTiersPayeur;
import '../parametres/parametres_clinique.dart' show seuilSeme, tranchesBalanceAgeePatient;
import '../pilotage/pil_stats.dart' show pilCleDelaiAberrationImagerie, pilDelaisDemandeRendu;
import 'tbb_regles.dart';

/// TABLEAUX DE BORD DES RESPONSABLES RADIOLOGIE ET ASSURANCE (demande de la Direction du 25/11/2026 : « indicateurs du métier, liste du jour, alertes, accès rapides ;
/// aucune valeur inventée »). Ce sont des LECTURES : tout est compté depuis les registres réels (`demandesImagerie`, `resultatsImagerie`, `examensImagerie` ; `factures`,
/// `patients`, `assureurs`, `relances`, `facturesMere`, `facturesTiers`, `reglementsTiers`, `lettragesTiers`). Une donnée qui manque se dit (`null` → « non disponible »), jamais zéro.
/// Les seuils sont des RÉGLAGES datés passés par l'appelant (aucun littéral métier ici).

// ---------------------------------------------------------------------------------------------------------------------------------------------
// Responsable Radiologie — il EXÉCUTE l'imagerie, il ne prescrit pas ; aucun montant.
// ---------------------------------------------------------------------------------------------------------------------------------------------

/// Le délai (jours) au-delà duquel une demande payée ou exécutée sans compte rendu RENDU est une alerte : réglage daté, valeur d'attente 7, proposition à valider.
const String tbbCleAlerteSansCompteRenduJours = 'imagerie.alerteSansCompteRenduJours';

/// Ce que le tableau de bord du Responsable Radiologie lit.
class TbbRadiologie {
  const TbbRadiologie({
    required this.releve,
    required this.duJour,
    required this.urgentes,
    required this.sansCompteRendu,
    required this.parModalite,
    required this.delaiMoyenHeures,
    required this.pairesDelai,
    required this.seuilSansCompteRenduJours,
  });

  /// Le premier regard (examens payés à exécuter) et les indicateurs.
  final TbbReleve releve;

  /// Les demandes du jour (date de la demande = aujourd'hui), les plus anciennes d'abord.
  final List<TbbFiche> duJour;

  /// Les demandes URGENTES dont le compte rendu n'est pas encore rendu (`urgent` vrai, statut autre que `validee`).
  final List<TbbFiche> urgentes;

  /// Les demandes payées ou exécutées depuis [seuilSansCompteRenduJours] jours ou plus, sans compte rendu rendu.
  final List<TbbFiche> sansCompteRendu;

  /// Les demandes du MOIS par modalité (libellé, nombre), dans l'ordre des modalités ; les modalités à zéro sont omises.
  final List<(String, int)> parModalite;

  /// Le délai moyen demande → rendu des comptes rendus rendus ce mois-ci (heures) ; `null` : aucune paire tracée, NON CALCULABLE.
  final int? delaiMoyenHeures;
  final int pairesDelai;
  final int seuilSansCompteRenduJours;
}

/// La modalité d'une demande : celle qu'elle porte, à défaut celle de son examen au catalogue.
String tbbModaliteDemande(TbbFiche d, Iterable<TbbFiche> catalogue) =>
    tbbVrai(d['modalite']) ? '${d['modalite']}' : modaliteDemandeDeExamen(catalogue, d['examenCode']);

TbbRadiologie tbbRadiologie({
  required Iterable<TbbFiche> demandes,
  required Iterable<TbbFiche> comptesRendus,
  required Iterable<TbbFiche> catalogue,
  required DateTime auj,
  int? seuilSansCompteRenduJours,
  int? delaiAberrationJours,
}) {
  final seuil = seuilSansCompteRenduJours ?? seuilSeme(tbbCleAlerteSansCompteRenduJours);
  final aberration = delaiAberrationJours ?? seuilSeme(pilCleDelaiAberrationImagerie);
  final dems = tbbActives(demandes);
  final crs = tbbActives(comptesRendus);
  final mois = iso(auj).substring(0, 7);
  String moisDe(Object? v) {
    final s = '${v ?? ''}';
    return s.length >= 7 ? s.substring(0, 7) : '';
  }

  final attenteCaisse = [for (final d in dems) if (d['statut'] == 'demandee') d];
  final payees = [for (final d in dems) if (d['statut'] == 'payee') d];
  final enCours = [for (final d in dems) if (d['statut'] == 'payee' || d['statut'] == 'executee') d];
  final brouillons = [for (final r in crs) if (r['statut'] != 'rendu') r];
  final aRediger = [for (final r in brouillons) if (!tbbVrai('${r['conclusion'] ?? ''}'.trim())) r];
  final aRendre = [for (final r in brouillons) if (tbbVrai('${r['conclusion'] ?? ''}'.trim())) r];
  final rendusMois = [for (final r in crs) if (r['statut'] == 'rendu' && moisDe(r['renduLe'] ?? r['date']) == mois) r];
  final duJour = tbbDuJour(dems, 'dateHeure', auj)..sort((a, b) => '${a['dateHeure']}'.compareTo('${b['dateHeure']}'));
  final urgentes = [for (final d in dems) if (d['urgent'] == true && d['statut'] != 'validee') d];
  final sansCr = [
    for (final d in enCours)
      if (tbbDate(d['dateHeure']) case final t? when tbbJoursEntre(DateTime(t.year, t.month, t.day), DateTime(auj.year, auj.month, auj.day)) >= seuil) d
  ]..sort((a, b) => '${a['dateHeure']}'.compareTo('${b['dateHeure']}'));
  final duMois = [for (final d in dems) if (moisDe(d['dateHeure']) == mois) d];
  final parModalite = <(String, int)>[
    for (final m in modalitesDemandeImagerie)
      if (duMois.where((d) => tbbModaliteDemande(d, catalogue) == m.code).length case final n when n > 0) (m.libelle, n)
  ];
  final delais = pilDelaisDemandeRendu(dems, rendusMois, aberrationHeures: 24 * aberration);
  final delaiMoyen = delais.isEmpty ? null : tbbArrondiJs(delais.fold<double>(0, (a, x) => a + x) / delais.length);
  return TbbRadiologie(
    releve: TbbReleve(
      TbbRegard(
        valeur: payees.length,
        unite: 'examen(s) d’imagerie',
        question: 'payés, à exécuter',
        vide: 'Aucun examen payé n’attend d’être exécuté.',
        ton: 'warning',
        icone: 'scan-line',
        ecran: 'm2-dashboard-imagerie',
        lienLabel: 'Poste d’imagerie',
        note: 'Une demande encore à la caisse n’est pas exécutable.',
      ),
      [
        TbbKpi('En attente de la caisse', nombre(attenteCaisse.length), 'clock', 'neutral'),
        TbbKpi('Payés, à exécuter', nombre(payees.length), 'scan-line', payees.isEmpty ? 'success' : 'warning'),
        TbbKpi('Demandes du jour', nombre(duJour.length), 'calendar', 'navy'),
        TbbKpi('Urgentes en cours', nombre(urgentes.length), 'alert-triangle', urgentes.isEmpty ? 'success' : 'danger'),
        TbbKpi('Comptes rendus à rédiger', nombre(aRediger.length), 'file-clock', 'info', indice: 'Brouillons sans conclusion'),
        TbbKpi('Comptes rendus à rendre', nombre(aRendre.length), 'send', aRendre.isEmpty ? 'neutral' : 'warning', indice: 'Conclusion rédigée, pas encore rendus au prescripteur'),
        TbbKpi('Rendus ce mois-ci', nombre(rendusMois.length), 'check-check', 'success'),
        TbbKpi('Délai moyen de rendu', delaiMoyen == null ? 'non disponible' : '${nombre(delaiMoyen)} h', 'clock-alert', delaiMoyen == null ? 'neutral' : 'info',
            indice: delaiMoyen == null ? 'Aucune paire demande → compte rendu tracée ce mois-ci' : '${nombre(delais.length)} paire(s) tracée(s) ce mois-ci'),
      ],
    ),
    duJour: duJour,
    urgentes: urgentes,
    sansCompteRendu: sansCr,
    parModalite: parModalite,
    delaiMoyenHeures: delaiMoyen,
    pairesDelai: delais.length,
    seuilSansCompteRenduJours: seuil,
  );
}

// ---------------------------------------------------------------------------------------------------------------------------------------------
// Responsable Assurance — assurances, tiers payeurs et créances ; ni comptabilité ni dossier médical.
// ---------------------------------------------------------------------------------------------------------------------------------------------

/// Une ligne de la balance âgée des assureurs en QUATRE tranches (`tranchesBalanceAgeePatient` sur les bornes du réglage de la balance des assureurs : 0 à 30, 31 à 60,
/// 61 à 90, plus de 90 avec les valeurs d'attente).
class TbbCreanceAssureur {
  const TbbCreanceAssureur(this.code, this.nom, this.tranches, this.total);
  final String code, nom;
  final List<double> tranches;
  final double total;
}

/// Une ligne « factures à un tiers » d'un tiers payeur : pièces émises, brouillons (en attente d'émission), reste dû, dont échu (échéance dépassée).
class TbbLigneTiers {
  const TbbLigneTiers({required this.code, required this.nom, required this.type, required this.emises, required this.brouillons, required this.du, required this.echu, required this.echeanceIncalculable});
  final String code, nom, type;
  final int emises, brouillons, du, echu, echeanceIncalculable;
}

/// Un relevé mensuel à émettre : la compagnie a des prises en charge sur le mois et AUCUNE facture mère ne couvre ce mois.
class TbbReleveAEmettre {
  const TbbReleveAEmettre(this.code, this.nom, this.factures, this.partAssureur);
  final String code, nom;
  final int factures;
  final double partAssureur;
}

class TbbAssurance {
  const TbbAssurance({
    required this.releve,
    required this.prisesEnChargeDuJour,
    required this.libellesTranches,
    required this.creancesAssureurs,
    required this.tiers,
    required this.moisReleve,
    required this.relevesAEmettre,
    required this.reglementsMois,
    required this.nbReglementsMois,
    required this.cartesExpirees,
  });
  final TbbReleve releve;

  /// Les factures du jour qui portent une part assureur (prises en charge du jour).
  final List<TbbFiche> prisesEnChargeDuJour;
  final List<String> libellesTranches;
  final List<TbbCreanceAssureur> creancesAssureurs;
  final List<TbbLigneTiers> tiers;

  /// Le mois relevé (`AAAA-MM`, le mois précédent) et les compagnies dont le relevé reste à émettre.
  final String moisReleve;
  final List<TbbReleveAEmettre> relevesAEmettre;

  /// Les règlements reçus ce mois-ci : factures mères (règlements datés) et factures à un tiers (`reglementsTiers`).
  final double reglementsMois;
  final int nbReglementsMois;
  final int cartesExpirees;
}

String _j(Object? v) {
  final s = '${v ?? ''}';
  return s.length >= 10 ? s.substring(0, 10) : s;
}

/// Le rang (0 à 3) d'une ancienneté dans les quatre tranches : borne basse EXCLUE, borne haute INCLUSE ; la dernière est ouverte.
int tbbRangTranche(int jours, List<({String libelle, int min, int? max})> tranches) {
  for (var i = 0; i < tranches.length; i++) {
    final t = tranches[i];
    if (jours > t.min && (t.max == null || jours <= t.max!)) return i;
  }
  return 0;
}

TbbAssurance tbbAssurance({
  required Iterable<TbbFiche> assureurs,
  required Iterable<TbbFiche> patients,
  required Iterable<TbbFiche> factures,
  required Iterable<TbbFiche> relances,
  required Iterable<TbbFiche> facturesMere,
  required Iterable<TbbFiche> facturesTiers,
  required Iterable<TbbFiche> reglementsTiers,
  required Iterable<TbbFiche> lettragesTiers,
  required bool Function(TbbFiche) carteValide,
  required ({int borne1, int borne2}) bornesAssureurs,
  required ({int borne1, int borne2}) bornesTiers,
  required DateTime auj,
}) {
  final assu = tbbActives(assureurs);
  final k = assKpisDashboard(assureurs: assu, patients: tbbActives(patients), factures: tbbActives(factures), carteValide: carteValide);
  final fa = assFacturesAssurance(tbbActives(factures));
  final jour = iso(auj);
  final mois = jour.substring(0, 7);
  final pecJour = [for (final f in fa) if (_j(f['date']) == jour && nombreOuZero(f['partAssurance']) > 0) f];

  // Balance âgée des assureurs en quatre tranches (part assureur des factures prises en charge, âge = date de la facture → aujourd'hui).
  final tranches = tranchesBalanceAgeePatient(bornesAssureurs.borne1, bornesAssureurs.borne2);
  final creances = <TbbCreanceAssureur>[];
  for (final a in assu) {
    final code = '${a['code']}', nom = '${a['nom']}';
    final t = List<double>.filled(tranches.length, 0);
    for (final f in fa) {
      if (f['assureur'] != code && f['assureur'] != nom) continue;
      final part = nombreOuZero(f['partAssurance']).toDouble();
      if (part <= 0) continue;
      t[tbbRangTranche(assJours(f['date'], DateTime.utc(auj.year, auj.month, auj.day)), tranches)] += part;
    }
    final total = t.fold<double>(0, (x, y) => x + y);
    if (total > 0) creances.add(TbbCreanceAssureur(code, nom, t, total));
  }
  creances.sort((a, b) => b.total.compareTo(a.total));

  // Factures à un tiers : la balance du domaine (émises, dû, échu) et les brouillons (en attente d'émission), par tiers payeur.
  final ft = [for (final f in facturesTiers) if (f['statut'] != 'archive' && f['type'] == typeFactureTiersPayeur) f];
  final bal = tiersCreances(date: jour, factures: ft, lettrages: lettragesTiers, reglements: reglementsTiers, bornes: bornesTiers);
  final parCode = <String, TbbLigneTiers>{};
  for (final l in (bal['lignes'] as List).cast<Map<String, Object?>>()) {
    parCode['${l['code']}'] = TbbLigneTiers(
        code: '${l['code']}',
        nom: '${l['nom'] ?? l['code']}',
        type: '${l['type'] ?? ''}',
        emises: l['factures'] as int,
        brouillons: 0,
        du: l['du'] as int,
        echu: l['enRetard'] as int,
        echeanceIncalculable: l['echeanceIncalculable'] as int);
  }
  for (final f in ft) {
    if (f['statut'] != statutFactureTiersBrouillon) continue;
    final c = tiersCleDe(f);
    final p = parCode[c];
    parCode[c] = TbbLigneTiers(
        code: c,
        nom: p?.nom ?? '${f['tiersNom'] ?? f['acheteurNom'] ?? c}',
        type: p?.type ?? '${f['tiersType'] ?? ''}',
        emises: p?.emises ?? 0,
        brouillons: (p?.brouillons ?? 0) + 1,
        du: p?.du ?? 0,
        echu: p?.echu ?? 0,
        echeanceIncalculable: p?.echeanceIncalculable ?? 0);
  }
  final tiers = parCode.values.toList()..sort((a, b) => b.du != a.du ? b.du.compareTo(a.du) : a.nom.compareTo(b.nom));
  final emises = ft.where(tiersEstEmise).length;
  final brouillons = ft.where((f) => f['statut'] == statutFactureTiersBrouillon).length;
  final du = bal['total'] as int;
  final echu = tiers.fold<int>(0, (n, l) => n + l.echu);

  // Relevés mensuels à émettre : le mois PRÉCÉDENT ; une compagnie qui y a des prises en charge sans facture mère couvrant ce mois.
  final precedent = DateTime(auj.year, auj.month - 1, 1);
  final moisReleve = iso(precedent).substring(0, 7);
  final debutM = '$moisReleve-01', finM = iso(DateTime(precedent.year, precedent.month + 1, 0));
  final aEmettre = <TbbReleveAEmettre>[];
  for (final a in assu) {
    final code = '${a['code']}', nom = '${a['nom']}';
    final du0 = [for (final f in fa) if ((f['assureur'] == code || f['assureur'] == nom) && _j(f['date']).startsWith(moisReleve) && nombreOuZero(f['partAssurance']) > 0) f];
    if (du0.isEmpty) continue;
    final couvert = tbbActives(facturesMere).any((m) =>
        m['etat'] != 'brouillon' && (m['compagnieCode'] == code || m['compagnie'] == nom) && _j(m['debut']).compareTo(finM) <= 0 && _j(m['fin']).compareTo(debutM) >= 0);
    if (!couvert) aEmettre.add(TbbReleveAEmettre(code, nom, du0.length, assSomme(du0, 'partAssurance')));
  }

  // Règlements reçus ce mois-ci.
  var reglements = 0.0;
  var nbReg = 0;
  for (final m in tbbActives(facturesMere)) {
    for (final r in assReglementsDe(m)) {
      if (_j(r['date']).startsWith(mois)) {
        reglements += nombreOuZero(r['montant']);
        nbReg++;
      }
    }
  }
  for (final r in tbbActives(reglementsTiers)) {
    if (_j(r['date']).startsWith(mois)) {
      reglements += nombreOuZero(r['montant']);
      nbReg++;
    }
  }

  final aRelancer = [for (final r in tbbActives(relances)) if (r['statutRelance'] == 'en_attente') r];
  return TbbAssurance(
    releve: TbbReleve(
      TbbRegard(
        valeur: aRelancer.length,
        unite: 'relance(s)',
        question: 'en attente auprès des assureurs',
        vide: 'Aucune relance en attente.',
        ton: 'warning',
        icone: 'bell-ring',
        ecran: 'm9-relances',
        lienLabel: 'Relances',
        note: 'Une créance se relance avant d’être ancienne.',
      ),
      [
        TbbKpi('Prises en charge du jour', nombre(pecJour.length), 'id-card', 'navy', indice: 'Part assureur : ${money(assSomme(pecJour, 'partAssurance'))}'),
        TbbKpi('Assurés actifs', nombre(k.assures), 'users', 'navy'),
        TbbKpi('Cartes expirées', nombre(k.expirees), 'shield-alert', k.expirees > 0 ? 'danger' : 'success', indice: 'Facturation intégrale au patient tant que la carte n’est pas renouvelée'),
        TbbKpi('Créances des assureurs', money(k.creances), 'hand-coins', k.creances > 0 ? 'warning' : 'success', indice: 'Part assureur des factures prises en charge'),
        TbbKpi('Factures à un tiers émises', nombre(emises), 'file-check', 'info'),
        TbbKpi('Factures à un tiers en attente', nombre(brouillons), 'file-pen', brouillons > 0 ? 'warning' : 'neutral', indice: 'Brouillons non émis'),
        TbbKpi('Impayé des tiers', money(du), 'hourglass', echu > 0 ? 'danger' : (du > 0 ? 'warning' : 'success'), indice: 'Dont échu : ${money(echu)}'),
        TbbKpi('Règlements du mois', money(reglements), 'banknote', 'success', indice: '${nombre(nbReg)} règlement(s) reçu(s)'),
      ],
    ),
    prisesEnChargeDuJour: pecJour,
    libellesTranches: [for (final t in tranches) t.libelle],
    creancesAssureurs: creances,
    tiers: tiers,
    moisReleve: moisReleve,
    relevesAEmettre: aEmettre,
    reglementsMois: reglements,
    nbReglementsMois: nbReg,
    cartesExpirees: k.expirees,
  );
}
