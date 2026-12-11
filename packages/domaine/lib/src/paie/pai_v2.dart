/// M11 et PERSONNEL DE SOINS — compléments de la Direction (06/12/2026, source S18 : 11 écrans « Personnel de soins » et « Paie & primes »).
///
/// Règles PURES (aucune horloge, aucun magasin) : l'écran lit les fiches et les passe en argument ; les montants viennent du moteur unique
/// (`pai_moteur.dart`, `paiCalculer`). Rien n'est inventé : un taux sans source officielle est un PARAMÈTRE daté, sans valeur tant que la Direction ou le
/// comptable ne l'a pas réglé, et l'écran le dit (« à valider »). Vecteurs : `test/vecteurs/paie_v2.json`.
library;

import '../format/format_fr.dart';
import '../format/recherche.dart' show normaliser;
import '../rh/rh_v2_regles.dart' show rh2TypeJour;
import '../rh/rhb_regles.dart' show rhbTypePlanning, vacationCompteRh;
import 'pai_moteur.dart';

/// Un refus NOMMÉ : un code stable, un motif lisible, un geste de correction.
class PaiRefus {
  const PaiRefus(this.code, this.motif, this.geste);
  final String code, motif, geste;
  String get texte => '$code : $motif';
  @override
  String toString() => texte;
}

String _t(Object? v) => '${v ?? ''}'.trim();
num _n(Object? v) => v is num ? v : (num.tryParse('${v ?? ''}'.replaceAll(',', '.').trim()) ?? 0);
bool _actif(PaiFiche f) => f['statut'] != 'archive';
String _p2(int n) => n.toString().padLeft(2, '0');

// =================================================================================================================================================
// 1. PERSONNEL DE SOINS : prescripteurs, exécutants, intervenants externes
// =================================================================================================================================================

/// L'origine d'un praticien de la liste consolidée : `rh` (agent du personnel, ou soignant rattaché à sa fiche d'agent) ou `externe` (intervenant sans fiche d'agent :
/// radiologue, échographiste, biologiste vacataire, prescripteur extérieur).
const String paiOrigineRh = 'rh';
const String paiOrigineExterne = 'externe';

String paiOrigineIntervenant(PaiFiche f) {
  if (f['origine'] == 'personnel') return paiOrigineRh;
  if (f['origine'] == paiOrigineExterne) return paiOrigineExterne;
  return _t(f['personnelId']).isEmpty ? paiOrigineExterne : paiOrigineRh;
}

String paiLibelleOrigine(String origine) => origine == paiOrigineExterne ? 'Externe' : 'Personnel (RH)';

/// Le rôle clinique d'une fiche : `les_deux`, `prescripteur`, `executant` ou `aucun` (habilitations coupées).
String paiRoleClinique(PaiFiche f) {
  final p = f['prescrit'] == true, e = f['execute'] == true;
  return p && e ? 'les_deux' : (p ? 'prescripteur' : (e ? 'executant' : 'aucun'));
}

/// Le libellé d'un rôle clinique (énumération structurelle : les codes sont ceux de [paiRoleClinique]).
String paiLibelleRoleClinique(Object? role) => switch ('$role') {
      'les_deux' => 'Prescripteur et exécutant',
      'prescripteur' => 'Prescripteur',
      'executant' => 'Exécutant',
      'aucun' => 'Aucune habilitation active',
      _ => '—',
    };

/// Le filtre « rôle clinique » : `prescripteur` retient aussi qui cumule, `executant` de même.
bool paiRoleRetenu(PaiFiche f, String filtre) {
  if (filtre.isEmpty) return true;
  final r = paiRoleClinique(f);
  return switch (filtre) {
    'prescripteur' => r == 'prescripteur' || r == 'les_deux',
    'executant' => r == 'executant' || r == 'les_deux',
    _ => r == filtre,
  };
}

/// L'ORDRE de la liste consolidée : le personnel d'abord, les intervenants EXTERNES en dernier ; l'ordre alphabétique dans chaque groupe.
List<PaiFiche> paiOrdonnerIntervenants(Iterable<PaiFiche> l) {
  final rh = [for (final f in l) if (paiOrigineIntervenant(f) == paiOrigineRh) f];
  final ext = [for (final f in l) if (paiOrigineIntervenant(f) == paiOrigineExterne) f];
  int cmp(PaiFiche a, PaiFiche b) => normaliser(a['nomComplet']).compareTo(normaliser(b['nomComplet']));
  return [...(rh..sort(cmp)), ...(ext..sort(cmp))];
}

/// Le champ qui porte le N° d'inscription à l'Ordre sur la fiche de soignant. (Le champ `numeroOrdre` de la fiche d'AGENT est son numéro dans le registre du personnel :
/// ce n'est PAS l'Ordre professionnel, il ne s'imprime jamais comme tel.)
const String paiChampNumeroOrdre = 'numeroInscriptionOrdre';

/// LE N° D'INSCRIPTION À L'ORDRE d'un praticien, pour l'imprimer sur l'ordonnance, le certificat, le compte rendu : lu sur sa fiche de soignant, cherchée par
/// [id] (identifiant de la fiche de soignant, ou de la fiche d'agent qu'elle désigne par `personnelId`) puis, à défaut, par [nom] (sans accents ni casse). `null` quand
/// le praticien n'en porte pas : la pièce n'imprime alors aucune ligne (jamais un numéro supposé).
String? numeroOrdreDe(Iterable<PaiFiche> soignants, {Object? id, String? nom}) {
  final actifs = soignants.where(_actif).toList();
  PaiFiche? f;
  final i = _t(id);
  if (i.isNotEmpty) {
    f = actifs.where((s) => _t(s['id']) == i).firstOrNull ?? actifs.where((s) => _t(s['personnelId']) == i).firstOrNull;
  }
  final n = normaliser(nom);
  if (f == null && n.isNotEmpty) {
    f = actifs.where((s) => normaliser(s['nomComplet']) == n || normaliser('${s['nom'] ?? ''} ${s['prenom'] ?? ''}') == n).firstOrNull;
  }
  final v = _t(f?[paiChampNumeroOrdre]);
  return v.isEmpty ? null : v;
}

/// Le refus nommé (ou `null`) d'un INTERVENANT EXTERNE à créer : un nom, une qualité, aucun doublon avec un soignant ou un agent actif du même nom (la liste
/// consolidée n'en garderait qu'un).
PaiRefus? paiRefusIntervenantExterne(PaiFiche v, {Iterable<PaiFiche> soignants = const [], Iterable<PaiFiche> personnel = const [], Object? idModifie}) {
  final nom = _t(v['nomComplet']);
  if (nom.isEmpty) return const PaiRefus('INTERVENANT_NOM_REQUIS', 'Un intervenant externe porte son nom.', 'Saisir le nom et les prénoms.');
  if (_t(v['qualite']).isEmpty) return const PaiRefus('INTERVENANT_QUALITE_REQUISE', 'Un intervenant externe porte sa qualité.', 'Choisir la qualité (médecin, sage-femme, infirmier…).');
  final n = normaliser(nom);
  for (final f in [...soignants, ...personnel].where(_actif)) {
    if (idModifie != null && f['id'] == idModifie) continue;
    if (normaliser(f['nomComplet']) == n) {
      return PaiRefus('INTERVENANT_DOUBLON', '« $nom » figure déjà dans la liste (${_t(f['personnelId']).isEmpty && f['fonction'] == null ? 'soignant habilité' : 'personnel'}).',
          'Ouvrir la fiche existante et y activer l’habilitation, au lieu d’en créer une seconde.');
    }
  }
  return null;
}

/// La fiche d'un intervenant externe telle qu'elle s'écrit (collection `soignants`) : `origine: externe`, aucune fiche d'agent.
PaiFiche paiFicheIntervenantExterne(PaiFiche v) => {
      ...v,
      'nomComplet': _t(v['nomComplet']),
      'origine': paiOrigineExterne,
      'personnelId': null,
      'prescrit': v['prescrit'] == true,
      'execute': v['execute'] == true,
      'realiseImagerie': v['realiseImagerie'] == true,
      'valideLabo': v['valideLabo'] == true,
      'source': 'Intervenant externe saisi à « Prescripteurs & exécutants »',
    };

/// Les HABILITATIONS qu'un écran peut activer ou désactiver sur une fiche : (champ, libellé).
const List<(String, String)> paiHabilitations = [
  ('prescrit', 'Prescrire'),
  ('execute', 'Exécuter les soins'),
  ('realiseImagerie', 'Réaliser et valider l’imagerie'),
  ('valideLabo', 'Valider les résultats de laboratoire'),
];

// =================================================================================================================================================
// 2. AVANCES : le net acquis
// =================================================================================================================================================

/// UNE AVANCE NE DÉPASSE PAS LE NET ACQUIS (Direction, 06/12/2026) : [netAcquis] est le net à payer du mois d'octroi calculé par le moteur AVANT cette avance
/// (`null` : l'agent n'est pas calculable, faute de salaire de base). Rend le refus nommé, ou `null` (pile au net : acceptée).
PaiRefus? paiRefusAvanceNetAcquis(num montant, num? netAcquis, {String agent = 'l’agent'}) {
  if (netAcquis == null) {
    return PaiRefus('AVANCE_NET_NON_CALCULABLE', 'Le net acquis de $agent n’est pas calculable : son salaire de base n’est pas renseigné.',
        'Renseigner le salaire à la fiche de l’agent (Personnel), puis saisir l’avance.');
  }
  if (montant <= 0) return const PaiRefus('AVANCE_MONTANT_INVALIDE', 'Le montant de l’avance doit être positif.', 'Saisir un montant en FCFA.');
  if (montant > netAcquis) {
    return PaiRefus('AVANCE_SUPERIEURE_AU_NET', 'L’avance de ${money(montant)} dépasse le net acquis de $agent ce mois-ci (${money(netAcquis < 0 ? 0 : netAcquis)}).',
        'Réduire le montant au net acquis au plus, ou passer par un prêt (écran « Prêts et avances »).');
  }
  return null;
}

// =================================================================================================================================================
// 3. PRÊTS : validation de la Direction, suspension, report
// =================================================================================================================================================

const Map<String, String> paiLibellesStatutPret = {
  'a_valider': 'À valider (Direction)',
  'valide': 'Validé',
  'refuse': 'Refusé',
  'suspendu': 'Suspendu',
  'solde': 'Soldé',
};

/// L'état lisible d'un prêt : soldé, suspendu, à valider, refusé ou validé (un prêt d'avant la validation, sans `statutPret`, se lit validé).
String paiStatutPret(PaiFiche p) {
  if (p['statutPret'] == 'refuse') return 'refuse';
  if (p['statutPret'] == 'a_valider') return 'a_valider';
  if (paiSoldePret(p) <= 0) return 'solde';
  if (p['suspendu'] == true) return 'suspendu';
  return 'valide';
}

/// LA VALIDATION D'UN PRÊT par la Direction : jamais par qui l'a saisi (séparation des tâches, comme la paie). Rend le refus nommé, ou `null`.
PaiRefus? paiRefusValidationPret(PaiFiche p, {required String validateur, String? validateurId}) {
  if (p['statutPret'] != 'a_valider') return const PaiRefus('PRET_DEJA_TRAITE', 'Ce prêt n’est plus à valider.', 'Aucun geste : la décision est déjà prise.');
  if (_t(validateur).isEmpty) return const PaiRefus('VALIDATEUR_INCONNU', 'L’agent connecté n’est pas identifié.', 'Se reconnecter avant de valider.');
  final auteurId = _t(p['creeParId']);
  final meme = auteurId.isNotEmpty && validateurId != null ? auteurId == validateurId : normaliser(p['creePar'] ?? p['_creePar']) == normaliser(validateur);
  if (meme) {
    return PaiRefus('PRET_SEPARATION', 'Le prêt ${_t(p['reference'])} a été saisi par ${_t(p['creePar'] ?? p['_creePar'])} : il doit être validé par une autre personne.',
        'Faire valider le prêt par la Direction.');
  }
  return null;
}

/// REPORTER L'ÉCHÉANCE du mois [mois] (`AAAA-MM`) : elle glisse au mois suivant, l'échéancier s'allonge d'un mois. Rend la liste `reports` à écrire, ou un refus nommé.
({PaiRefus? refus, List<String>? reports}) paiReporterEcheance(PaiFiche p, String mois) {
  final e = paiEcheancier(p).where((x) => x.mois == mois).firstOrNull;
  if (e == null) return (refus: PaiRefus('ECHEANCE_INCONNUE', 'Aucune échéance du prêt ${_t(p['reference'])} ne tombe en $mois.', 'Choisir un mois de l’échéancier.'), reports: null);
  if (e.retenue) {
    return (refus: PaiRefus('ECHEANCE_RETENUE', 'L’échéance de $mois a déjà été retenue sur un bulletin validé : elle ne se reporte plus.', 'Reporter une échéance encore à retenir.'), reports: null);
  }
  return (refus: null, reports: [...{for (final x in (p['reports'] as List? ?? const [])) '$x'}, mois]..sort());
}

/// SUSPENDRE un prêt à partir de [mois] : plus aucune échéance n'est retenue tant qu'il est suspendu. Rend les champs à écrire, ou un refus nommé.
({PaiRefus? refus, PaiFiche? champs}) paiSuspendrePret(PaiFiche p, String mois, String motif) {
  if (p['suspendu'] == true) return (refus: const PaiRefus('PRET_DEJA_SUSPENDU', 'Ce prêt est déjà suspendu.', 'Le reprendre avant de le suspendre à nouveau.'), champs: null);
  if (paiSoldePret(p) <= 0) return (refus: const PaiRefus('PRET_SOLDE', 'Ce prêt est soldé : rien à suspendre.', 'Aucun geste.'), champs: null);
  if (_t(motif).isEmpty) return (refus: const PaiRefus('MOTIF_REQUIS', 'La suspension d’un prêt porte son motif.', 'Saisir le motif.'), champs: null);
  return (refus: null, champs: {'suspendu': true, 'suspenduDepuis': mois, 'motifSuspension': _t(motif)});
}

/// REPRENDRE un prêt suspendu au mois [mois] : chaque échéance non retenue tombée pendant la suspension est REPORTÉE (l'échéancier glisse), rien n'est perdu.
({PaiRefus? refus, PaiFiche? champs}) paiReprendrePret(PaiFiche p, String mois) {
  if (p['suspendu'] != true) return (refus: const PaiRefus('PRET_NON_SUSPENDU', 'Ce prêt n’est pas suspendu.', 'Aucun geste.'), champs: null);
  final depuis = _t(p['suspenduDepuis']);
  var q = {...p};
  // On reporte une à une les échéances de la période de suspension, jusqu'à ce qu'aucune ne tombe entre `depuis` et le mois de reprise (exclu).
  for (var garde = 0; garde < 240; garde++) {
    final e = paiEcheancier(q).where((x) => !x.retenue && x.mois.compareTo(depuis) >= 0 && x.mois.compareTo(mois) < 0).firstOrNull;
    if (e == null) break;
    q = {...q, 'reports': paiReporterEcheance(q, e.mois).reports};
  }
  return (refus: null, champs: {'suspendu': false, 'suspenduDepuis': null, 'repris': mois, 'reports': q['reports'] ?? const <String>[]});
}

// =================================================================================================================================================
// 4. CALCUL : l'état de chaque agent
// =================================================================================================================================================

const Map<String, String> paiLibellesStatutCalcul = {
  'a_calculer': 'À calculer',
  'brouillon': 'Brouillon',
  'anomalie': 'Anomalie',
  'verrouille': 'Verrouillé',
};

/// Le bulletin ACTIF d'un agent pour une période, ou `null`.
PaiFiche? paiBulletinDeLaPeriode(Iterable<PaiFiche> bulletins, Object? employeId, String periode) =>
    bulletins.where(_actif).where((b) => b['employeId'] == employeId && b['periode'] == periode).firstOrNull;

/// L'ÉTAT d'un agent au calcul de la période : `verrouille` (bulletin validé ou diffusé : jamais recalculé), `brouillon` (bulletin à valider), `anomalie` (net négatif ou brut nul :
/// à corriger avant de générer), `a_calculer` (aucun bulletin).
String paiStatutCalcul(PaiCalcul c, Iterable<PaiFiche> bulletins) {
  final b = paiBulletinDeLaPeriode(bulletins, c.employe['id'], c.periode);
  if (b != null) return b['statutBulletin'] == 'a_valider' ? 'brouillon' : 'verrouille';
  return c.net < 0 || c.brut <= 0 ? 'anomalie' : 'a_calculer';
}

/// Le motif d'une anomalie, ou `null`.
String? paiMotifAnomalie(PaiCalcul c) {
  if (c.brut <= 0) return 'Brut nul : salaire de base absent ou à zéro.';
  if (c.net < 0) return 'Net négatif (${money(c.net)}) : retenues supérieures au brut ; reporter une échéance ou réduire une retenue.';
  return null;
}

/// RECALCULER UN AGENT : les champs du bulletin « à valider » refaits sur le calcul du jour (même référence, même auteur). Un bulletin validé ou diffusé est
/// VERROUILLÉ : refus nommé.
({PaiRefus? refus, PaiFiche? champs}) paiRecalculBulletin(PaiCalcul c, PaiFiche bulletin) {
  if (bulletin['statutBulletin'] != 'a_valider') {
    return (refus: PaiRefus('BULLETIN_VERROUILLE', 'Le bulletin ${_t(bulletin['reference'])} est ${bulletin['statutBulletin'] == 'diffuse' ? 'diffusé' : 'validé'} : il ne se recalcule plus.', 'Une régularisation passe par la paie du mois suivant.'), champs: null);
  }
  final f = paiBulletinDe(c, _t(bulletin['reference']), genereePar: bulletin['genereePar'] as String?, genereeParId: bulletin['genereeParId'] as String?, dateGeneration: bulletin['dateGeneration'] as String?);
  return (refus: null, champs: f);
}

// =================================================================================================================================================
// 5. TABLEAU DE BORD : mois contre mois précédent, évolution réelle
// =================================================================================================================================================

/// Une grandeur de la paie, au mois et au mois précédent.
class PaiEcart {
  const PaiEcart(this.libelle, this.mois, this.precedent);
  final String libelle;
  final num mois, precedent;
  num get ecart => mois - precedent;

  /// La variation en pourcentage ; `null` quand le mois précédent vaut zéro (non calculable, jamais « +100 % »).
  double? get pourcentage => precedent == 0 ? null : (mois - precedent) * 100 / precedent;
}

/// Les grandeurs du tableau de bord, M contre M-1 : brut, net, CNSS salariale, CNSS patronale, ITS, VPS, ORTB, coût employeur.
List<PaiEcart> paiComparerMois(Iterable<PaiCalcul> m, Iterable<PaiCalcul> m1) => [
      PaiEcart('Masse salariale brute', paiSomme(m, (x) => x.brut), paiSomme(m1, (x) => x.brut)),
      PaiEcart('Net à payer', paiSomme(m, (x) => x.net), paiSomme(m1, (x) => x.net)),
      PaiEcart('CNSS part salariale', paiSomme(m, (x) => x.cnssOuvriere), paiSomme(m1, (x) => x.cnssOuvriere)),
      PaiEcart('CNSS part patronale', paiSomme(m, (x) => x.cnssPatronale), paiSomme(m1, (x) => x.cnssPatronale)),
      PaiEcart('ITS', paiSomme(m, (x) => x.its), paiSomme(m1, (x) => x.its)),
      PaiEcart('VPS', paiSomme(m, (x) => x.vps), paiSomme(m1, (x) => x.vps)),
      PaiEcart('ORTB', paiSomme(m, (x) => x.ortb), paiSomme(m1, (x) => x.ortb)),
      PaiEcart('Coût employeur', paiSomme(m, (x) => x.coutEmployeur), paiSomme(m1, (x) => x.coutEmployeur)),
    ];

/// « + 3,2 % », « − 1,0 % », ou « — » (non calculable).
String paiPourcentageEcart(PaiEcart e) {
  final p = e.pourcentage;
  if (p == null) return '—';
  final s = p.abs().toStringAsFixed(1).replaceAll('.', ',');
  return p >= 0 ? '+ $s %' : '− $s %';
}

/// L'ÉVOLUTION RÉELLE de la masse salariale brute sur les mois [mois] de l'exercice [annee] (remplace le tirage à graine de la maquette) : pour chaque mois, la somme
/// des BULLETINS enregistrés s'il y en a (ce qui a été payé), sinon le calcul du moteur sur le personnel actif (ce qui serait payé).
List<num> paiEvolutionMasseReelle(List<int> mois, int annee, {required Iterable<PaiFiche> bulletins, required List<PaiCalcul> Function(int mois) calculer}) => [
      for (final mo in mois)
        () {
          final periode = paiPeriodeLibelle(annee, mo);
          final b = bulletins.where(_actif).where((x) => x['periode'] == periode).toList();
          if (b.isNotEmpty) return b.fold<num>(0, (a, x) => a + _n(x['brut']));
          return paiSomme(calculer(mo), (x) => x.brut);
        }()
    ];

// =================================================================================================================================================
// 6. HEURES SUPPLÉMENTAIRES : tranches paramétrées, import des présences
// =================================================================================================================================================

/// Les trois tranches de majoration : (code, libellé, clé du paramètre daté). Les taux sont des PARAMÈTRES « à valider » (définitions `paie.majorationHs*`).
const List<(String, String, String)> paiTranchesHs = [
  ('jour', 'Jour ouvrable', 'paie.majorationHsJour'),
  ('nuit', 'Nuit', 'paie.majorationHsNuit'),
  ('dimanche_ferie', 'Dimanche ou jour férié', 'paie.majorationHsDimancheFerie'),
];

String paiLibelleTrancheHs(Object? code) => paiTranchesHs.where((t) => t.$1 == '$code').firstOrNull?.$2 ?? _t(code);

/// Le taux de majoration réglé pour une tranche (lu au paramètre) : `null` quand il n'est pas réglé (vide) — l'écran le dit et exige une saisie.
num? paiTauxTrancheHs(Object? valeurParametre) {
  final t = _t(valeurParametre).replaceAll(',', '.');
  if (t.isEmpty) return null;
  final v = num.tryParse(t);
  return v == null || v < 0 ? null : v;
}

/// La tranche d'une heure supplémentaire faite le [date] : `dimanche_ferie` (dimanche, ou jour du référentiel des jours fériés), `nuit` (vacation de soirée ou de nuit),
/// sinon `jour`.
String paiTrancheDuJour(String date, {String? typeVacation, Iterable<PaiFiche> joursFeries = const []}) {
  final d = DateTime.tryParse(date);
  if (d != null && (d.weekday == DateTime.sunday || rh2TypeJour(date, joursFeries) == 'ferie')) return 'dimanche_ferie';
  if (typeVacation == 'soiree' || typeVacation == 'nuit') return 'nuit';
  return 'jour';
}

int? _minutes(Object? h) {
  final m = RegExp(r'^(\d{1,2}):(\d{2})').firstMatch(_t(h));
  if (m == null) return null;
  return int.parse(m.group(1)!) * 60 + int.parse(m.group(2)!);
}

/// Une présence COMPTE-t-elle ? Présente, non archivée, validée ou d'avant le circuit (aucun état écrit).
bool _presenceCompte(PaiFiche p) {
  if (!_actif(p)) return false;
  if (p['etat'] != null && p['etat'] != 'present') return false;
  final e = p['validationEtat'];
  return e == null || e == '' || e == 'valide' || e == 'validee';
}

/// L'IMPORT DES HEURES SUPPLÉMENTAIRES depuis les PRÉSENCES (pointage) et le PLANNING, EN LECTURE : pour chaque présence validée du mois [mois] (0 à 11) de [annee], la durée
/// pointée (arrivée → départ) au-delà de la durée des vacations planifiées et validées du même jour. Aucune durée contractuelle n'est supposée : un jour sans vacation
/// planifiée n'est pas proposé. Arrondi à la demi-heure inférieure ; moins d'une demi-heure : rien. Une présence déjà importée (`presenceId`) n'est jamais reproposée.
/// Rend des déclarations « en attente de validation » : elles n'entrent au brut qu'une fois validées.
List<PaiFiche> paiPropositionsHeuresSup({
  required Iterable<PaiFiche> presences,
  required Iterable<PaiFiche> planning,
  required int annee,
  required int mois,
  Iterable<PaiFiche> joursFeries = const [],
  Iterable<PaiFiche> existantes = const [],
}) {
  final deja = {for (final h in existantes.where(_actif)) _t(h['presenceId'])}..remove('');
  final prefixe = '${annee.toString().padLeft(4, '0')}-${_p2(mois + 1)}';
  final out = <PaiFiche>[];
  for (final p in presences.where(_presenceCompte)) {
    final date = _t(p['date']);
    if (!date.startsWith(prefixe) || deja.contains(_t(p['id']))) continue;
    final a = _minutes(p['heureArrivee']), d = _minutes(p['heureDepart']);
    if (a == null || d == null) continue;
    final pointe = d >= a ? d - a : d + 24 * 60 - a;
    final vacs = [
      for (final v in planning)
        if (_actif(v) && vacationCompteRh(v) && v['employeId'] == p['employeId'] && _t(v['date']).startsWith(date)) v
    ];
    final prevu = vacs.fold<num>(0, (s, v) => s + (rhbTypePlanning(v['type'])?.duree ?? 0)) * 60;
    if (prevu <= 0) continue;
    final excedent = pointe - prevu;
    if (excedent < 30) continue;
    final heures = (excedent / 30).floor() / 2;
    out.add({
      'employeId': p['employeId'],
      'date': date,
      'periode': paiPeriodeLibelle(annee, mois),
      'heures': heures,
      'tranche': paiTrancheDuJour(date, typeVacation: vacs.map((v) => '${v['type']}').firstOrNull, joursFeries: joursFeries),
      'presenceId': p['id'],
      'motif': 'Dépassement du pointage sur la vacation planifiée',
      'valide': false,
      'origineSaisie': 'import_presences',
    });
  }
  return out;
}

// =================================================================================================================================================
// 7. BULLETIN : cumul imposable, fichier de virement
// =================================================================================================================================================

/// La base imposable d'un bulletin : brut après sanction, moins la CNSS salariale (la base de l'ITS).
num paiBaseImposable(PaiFiche b) => _n(b['brut']) - _n(b['sanction']) - _n(b['cnssOuvriere']);

/// LE CUMUL IMPOSABLE de l'année : la somme des bases imposables des bulletins ACTIFS de l'agent sur l'exercice [annee], de janvier au mois [mois] inclus.
num paiCumulImposable(Iterable<PaiFiche> bulletins, Object? employeId, int annee, int mois) => bulletins
    .where(_actif)
    .where((b) => b['employeId'] == employeId && _n(b['annee']).toInt() == annee && _n(b['mois']).toInt() <= mois)
    .fold<num>(0, (a, b) => a + paiBaseImposable(b));

/// Le mode de paiement du salaire lu à la fiche de l'agent ; « Non renseigné » sinon (jamais un mode supposé).
String paiModePaiement(PaiFiche? agent) {
  final m = _t(agent?['modePaiementSalaire'] ?? agent?['modePaiement']);
  return m.isEmpty ? 'Non renseigné' : m;
}

/// L'entête du fichier de virement : le format est GÉNÉRIQUE, à faire valider par la banque avant le premier envoi.
const String paiAvisFormatVirement = 'Format générique — à valider par la banque avant tout envoi';

/// LE FICHIER DE VIREMENT d'un lot (CSV, séparateur « ; ») : une ligne par bulletin à net positif, avec la banque et le compte LUS à la fiche de l'agent. Rend le texte et les
/// agents sans compte (ils restent dans le fichier, compte vide, et l'écran les nomme).
({String contenu, List<String> sansCompte, num total}) paiFichierVirement(Iterable<PaiFiche> lot, Iterable<PaiFiche> personnel, {required String periode, required String emetteur}) {
  final agents = {for (final a in personnel) '${a['id']}': a};
  String champ(Object? v) => _t(v).replaceAll(';', ',').replaceAll('\n', ' ');
  final lignes = <String>['# $paiAvisFormatVirement', '# Émetteur;${champ(emetteur)};Période;${champ(periode)}', 'Matricule;Nom et prénoms;Banque;Numéro de compte;Montant;Libellé'];
  final sans = <String>[];
  num total = 0;
  for (final b in lot.where(_actif)) {
    final net = _n(b['net']);
    if (net <= 0) continue;
    final a = agents['${b['employeId']}'];
    final compte = _t(a?['numeroCompte'] ?? a?['rib']);
    if (compte.isEmpty) sans.add(_t(b['employe']));
    total += net;
    lignes.add([champ(b['matricule']), champ(b['employe']), champ(a?['banque']), champ(compte), net.round().toString(), champ('Salaire $periode')].join(';'));
  }
  lignes.add('# Total;${total.round()};Lignes;${lignes.length - 3}');
  return (contenu: '${lignes.join('\r\n')}\r\n', sansCompte: sans, total: total);
}

// =================================================================================================================================================
// 8. COTISATIONS : transmission aux échéances fiscales
// =================================================================================================================================================

/// Une transmission : l'échéance visée (code du calendrier fiscal), le montant de la paie, la fiche d'échéance trouvée (ou `null` : l'écran le dit).
class PaiTransmission {
  const PaiTransmission(this.code, this.libelle, this.montant, this.echeance, this.refus);
  final String code, libelle;
  final num montant;
  final PaiFiche? echeance;
  final PaiRefus? refus;
}

/// LA TRANSMISSION DES COTISATIONS du mois [mois] (0 à 11) de [annee] aux ÉCHÉANCES FISCALES (`echeancesFiscales`, écran « Échéances fiscales » de la comptabilité) : ITS,
/// VPS et versement CNSS (deux parts) sur l'échéance mensuelle de la période ; ORTB Radio et Télé sur l'échéance annuelle, au seul mois de leur prélèvement. Une échéance
/// déjà payée ne se réécrit pas (refus nommé) ; une échéance absente se dit.
List<PaiTransmission> paiTransmissionsEcheances(Iterable<PaiCalcul> calc, Iterable<PaiFiche> echeances, int annee, int mois) {
  final periode = '${paiMois[mois]} $annee';
  final l = <(String, String, num, bool)>[
    ('ITS', 'ITS retenu', paiSomme(calc, (x) => x.its), true),
    ('VPS', 'VPS', paiSomme(calc, (x) => x.vps), true),
    ('CNSS-VERS', 'CNSS (parts salariale et patronale)', paiSomme(calc, (x) => x.cnssOuvriere + x.cnssPatronale), true),
    if (paiSomme(calc, (x) => x.ortbRadio) > 0) ('ORTB-RADIO', 'Redevance ORTB Radio', paiSomme(calc, (x) => x.ortbRadio), false),
    if (paiSomme(calc, (x) => x.ortbTele) > 0) ('ORTB-TELE', 'Redevance ORTB Télé', paiSomme(calc, (x) => x.ortbTele), false),
  ];
  return [
    for (final (code, lib, montant, mensuelle) in l)
      () {
        final e = echeances.where(_actif).where((x) => x['code'] == code && (mensuelle ? normaliser(x['periode']) == normaliser(periode) : _n(x['exercice']).toInt() == annee)).firstOrNull;
        final refus = e == null
            ? PaiRefus('ECHEANCE_ABSENTE', 'Aucune échéance « $code » pour ${mensuelle ? periode : 'l’exercice $annee'} au calendrier fiscal.', 'Générer les échéances de l’exercice (Comptabilité > Échéances fiscales).')
            : (e['paye'] == true
                ? PaiRefus('ECHEANCE_PAYEE', 'L’échéance « $code » de ${_t(e['periode'])} est déjà payée : son montant ne se réécrit pas.', 'Aucun geste ; un écart se régularise à l’échéance suivante.')
                : null);
        return PaiTransmission(code, lib, montant, e, refus);
      }()
  ];
}

/// Les champs posés sur l'échéance : le montant déclaré par la paie, sa source et la date de transmission.
PaiFiche paiChampsTransmission(PaiTransmission t, {required String periodePaie, required String date, required String acteur}) =>
    {'montantDeclare': t.montant, 'sourceMontant': 'Paie', 'periodePaie': periodePaie, 'transmisLe': date, 'transmisPar': acteur};

// =================================================================================================================================================
// 9. VALIDATION : ventilation analytique par service
// =================================================================================================================================================

/// LA VENTILATION ANALYTIQUE de la charge de paie d'un lot par SERVICE : (service, rémunérations, CNSS patronale, VPS). L'ordre est celui de la première apparition.
List<({String service, num remunerations, num cnssPatronale, num vps})> paiVentilationParService(Iterable<PaiFiche> lot) {
  final m = <String, List<num>>{};
  for (final b in lot.where(_actif)) {
    final s = _t(b['service']).isEmpty ? 'Sans service' : _t(b['service']);
    final v = m.putIfAbsent(s, () => [0, 0, 0]);
    v[0] += _n(b['brut']) - _n(b['sanction']);
    v[1] += _n(b['cnssPatronale']);
    v[2] += _n(b['vps']);
  }
  return [for (final e in m.entries) (service: e.key, remunerations: e.value[0], cnssPatronale: e.value[1], vps: e.value[2])];
}

/// Ventile les lignes de DÉBIT d'une pièce de paie (rémunérations, CNSS patronale, VPS) par service : une ligne par service et par compte, au centre analytique
/// [centreDuService] ; les crédits restent globaux. La pièce reste ÉQUILIBRÉE au franc (le dernier service porte l'arrondi éventuel).
List<PaiFiche> paiVentilerPiece(List<PaiFiche> fiches, Iterable<PaiFiche> lot, String Function(String service) centreDuService, {required Map<String, String> comptesCharges}) {
  final v = paiVentilationParService(lot);
  if (v.isEmpty) return fiches;
  final out = <PaiFiche>[];
  for (final f in fiches) {
    final cle = comptesCharges.entries.where((e) => e.value == f['compte'] && _n(f['debit']) > 0).firstOrNull?.key;
    if (cle == null) {
      out.add(f);
      continue;
    }
    num part(({String service, num remunerations, num cnssPatronale, num vps}) x) => switch (cle) {
          'remuneration' => x.remunerations,
          'chargesSociales' => x.cnssPatronale,
          _ => x.vps,
        };
    final total = _n(f['debit']);
    num reparti = 0;
    final parts = [for (final x in v) if (part(x) != 0) x];
    for (var i = 0; i < parts.length; i++) {
      final x = parts[i];
      final montant = i == parts.length - 1 ? total - reparti : part(x);
      reparti += montant;
      out.add({...f, 'debit': montant, 'centreCout': centreDuService(x.service), 'service': x.service, 'libelle': '${f['libelle']} — ${x.service}'});
    }
  }
  return out;
}
