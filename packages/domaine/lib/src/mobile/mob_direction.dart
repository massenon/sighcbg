/// LE TÉLÉPHONE DE LA DIRECTION (Direction, 23/11/2026) : consulter, sur son téléphone, le TABLEAU DE BORD, « PILOTAGE & ANALYSE » et les VALIDATIONS en attente.
///
/// Ce que le téléphone reçoit est un instantané d'AGRÉGATS NON NOMINATIFS (le même que celui que la mère publie au relais, ADR-0007, `ikCalculer`), plus la liste des éléments
/// de référentiel à valider (libellés d'éléments de la clinique : un tarif, une borne, un modèle ; jamais un patient). Il voyage par le canal des téléphones, CHIFFRÉ de bout
/// en bout (message `tableau_direction`), et seulement vers un téléphone dont le code d'appairage porte le profil `direction` : la mère le décide, jamais le téléphone.
///
/// Trois règles :
///  * le droit vient de la MATRICE (écrans `tableau-de-bord`, `pilotage`, `validations` reliés à l'écran du poste qui tient la même donnée), évalué à chaque affichage ;
///  * le schéma est FERMÉ et contrôlé aux deux bouts ([mobValiderTableauDirection]) : un champ en trop, une chaîne libre hors des libellés d'éléments, un type inattendu : refus ;
///  * une mesure non calculable vaut `null` et se dit « non disponible » : jamais zéro. La date de génération se montre toujours.
///
/// La VALIDATION (Direction, 23/11/2026, nuit) : le détenteur du geste réservé `valider_a_distance` la pose depuis son téléphone par une DÉCISION SIGNÉE déposée à la mère, qui la contrôle
/// et l'applique sous son rôle (`decision_signee_mobile.dart`) ; sans ce geste la commande est ABSENTE et le téléphone renvoie « à valider au poste » (refus nommé
/// [mobRefusValidationAuPoste]). Le canal SUIT l'interrupteur de publication : coupé, le téléphone dit [mobRefusPublicationSuspendue].
library;

import '../droits/gestes_reserves.dart' show gesteConsulterTableauMobile, gesteReserve;
import '../format/format_fr.dart' show nombre;
import '../mere/indicateurs_clinique.dart' show ikValider;
import '../mere/ventilations_clinique.dart' show ventValider;
import '../validation/validation.dart' show CompteFamille;
import 'mob_regles.dart' show RefusMobile;

/// Version du schéma du message. Le téléphone refuse une version qu'il ne connaît pas.
const int mobTableauVersion = 1;

/// Le profil de téléphone de la Direction (code d'appairage) : « pilotage », identifiant technique (jamais renommé). Les fonctions qu'il peut porter sont des identifiants de rôle de
/// la matrice : ceux qui détiennent le geste réservé [gesteConsulterTableauMobile] d'origine (jamais une liste de rôles écrite ici).
const String mobProfilDirection = 'pilotage';

/// Le libellé du profil (le simulateur de la maquette n'a pas ce profil : il est propre à ce téléphone).
const String mobLibelleProfilDirection = 'Direction (consultation)';

/// Les rôles qui peuvent porter ce profil d'origine (dérivés du geste réservé).
List<String> get mobFonctionsDirection => gesteReserve(gesteConsulterTableauMobile)?.rolesDefaut ?? const [];

/// Le libellé d'une fonction du téléphone de la Direction : celui du rôle dans la matrice de la clinique ([libelles], issu du manifeste), à défaut son identifiant.
String mobLibelleFonctionDirection(String fonction, [Map<String, String> libelles = const {}]) => libelles[fonction] ?? fonction;

/// Les écrans du téléphone de la Direction et l'écran du poste dont ils portent le droit.
const Map<String, String> mobEcransDirection = {
  'tableau-de-bord': 'm12-tableau-decisionnel',
  'pilotage': 'dash-direction',
  'validations': 'adm-validations',
};

const Map<String, String> mobLibellesEcransDirection = {
  'tableau-de-bord': 'Tableau de bord décisionnel',
  'pilotage': 'Pilotage & analyse',
  'validations': 'Validations en attente',
};

/// Au-delà de cette durée sans nouveau message, le tableau est dit ANCIEN à l'écran (graine : quatre fois l'intervalle de diffusion par défaut, 15 minutes).
const Duration mobTableauAncienApres = Duration(hours: 1);

/// Plafonds : un message reste de petite taille.
const int mobMaxFamillesValidation = 20;
const int mobMaxElementsParFamille = 20;
const int mobMaxLibelle = 120;

/// Une carte d'indicateur : libellé, chemin dans l'instantané, format, et ce qu'une variation signifie (`hausse` : bonne nouvelle ; `baisse` ; `neutre`).
class MobCarteIndicateur {
  const MobCarteIndicateur(this.id, this.libelle, this.chemin, this.format, this.sens);
  final String id, libelle, chemin, format, sens;
}

/// « Tableau de bord » : l'activité du mois, la facturation, le stock, la comptabilité (les mêmes mesures que le tableau de bord de la clinique au relais).
const List<MobCarteIndicateur> mobCartesTableau = [
  MobCarteIndicateur('consultations', 'Consultations du mois', 'activite_mois.m2_consultations', 'entier', 'hausse'),
  MobCarteIndicateur('visites', 'Visites du mois', 'activite_mois.m2_visites', 'entier', 'hausse'),
  MobCarteIndicateur('admissions', 'Admissions du mois', 'activite_mois.m3_admissions', 'entier', 'neutre'),
  MobCarteIndicateur('nouveaux_patients', 'Nouveaux patients du mois', 'patients.nouveaux_mois', 'entier', 'hausse'),
  MobCarteIndicateur('factures', 'Factures émises du mois', 'facturation_mois.factures_emises', 'entier', 'hausse'),
  MobCarteIndicateur('facture', 'Montant facturé du mois', 'facturation_mois.montant_facture', 'fcfa', 'hausse'),
  MobCarteIndicateur('encaisse', 'Montant encaissé du mois', 'facturation_mois.montant_encaisse', 'fcfa', 'hausse'),
  MobCarteIndicateur('reste_du', 'Reste dû du mois', 'facturation_mois.reste_du', 'fcfa', 'baisse'),
  MobCarteIndicateur('sous_seuil', 'Articles sous leur seuil', 'stock.articles_sous_seuil', 'entier', 'baisse'),
  MobCarteIndicateur('peremption', 'Lots proches de la péremption', 'stock.lots_proches_peremption', 'entier', 'baisse'),
  MobCarteIndicateur('perimes', 'Lots périmés en stock', 'stock.lots_perimes', 'entier', 'baisse'),
  MobCarteIndicateur('retards', 'Échéances fiscales en retard', 'comptabilite.echeances_en_retard', 'entier', 'baisse'),
  MobCarteIndicateur('brouillons', 'Brouillons comptables non validés', 'comptabilite.brouillons_non_valides', 'entier', 'baisse'),
];

/// « Pilotage & analyse » : la population suivie, l'occupation et les utilisateurs ; on y compare chaque mesure à l'instantané précédent reçu.
const List<MobCarteIndicateur> mobCartesPilotage = [
  MobCarteIndicateur('patients_actifs', 'Patients actifs', 'patients.actifs', 'entier', 'neutre'),
  MobCarteIndicateur('occupation', 'Taux d’occupation des lits', 'taux_occupation_lits_pct', 'pct', 'neutre'),
  MobCarteIndicateur('utilisateurs', 'Utilisateurs actifs', 'utilisateurs_actifs', 'entier', 'neutre'),
  MobCarteIndicateur('consultations', 'Consultations du mois', 'activite_mois.m2_consultations', 'entier', 'hausse'),
  MobCarteIndicateur('facture', 'Montant facturé du mois', 'facturation_mois.montant_facture', 'fcfa', 'hausse'),
  MobCarteIndicateur('encaisse', 'Montant encaissé du mois', 'facturation_mois.montant_encaisse', 'fcfa', 'hausse'),
  MobCarteIndicateur('reste_du', 'Reste dû du mois', 'facturation_mois.reste_du', 'fcfa', 'baisse'),
];

/// Ce que le téléphone affiche d'une famille à valider.
class MobElementAValider {
  const MobElementAValider(this.id, this.libelle);
  final String id, libelle;
}

class MobFamilleAValider {
  const MobFamilleAValider({required this.famille, required this.libelle, required this.module, required this.enAttente, required this.elements});
  final String famille, libelle, module;
  final int enAttente;
  final List<MobElementAValider> elements;
}

/// Le message du téléphone de la Direction, décodé et vérifié.
class MobTableauDirection {
  const MobTableauDirection({required this.genereLe, required this.instantane, required this.validations, this.ventilations});
  final DateTime genereLe;
  final Map<String, Object?> instantane;
  final List<MobFamilleAValider> validations;

  /// Les ventilations non nominatives (ADR-0007, amendement du 23/11/2026) ; `null` : la mère n'en a pas joint.
  final Map<String, Object?>? ventilations;

  int get totalAValider => validations.fold(0, (s, f) => s + f.enAttente);
}

/// Construit le message à diffuser à un téléphone de la Direction. PURE : l'instantané vient du calculateur (`ikCalculer`), les comptes de `valReferentielsVisiblesPar`
/// (déjà restreints aux familles que le rôle valide). Seuls les éléments EN ATTENTE sont listés, avec leur seul libellé (rogné) ; le reste de la fiche ne part pas.
Map<String, Object?> mobConstruireTableauDirection({
  required Map<String, Object?> instantane,
  required List<CompteFamille> comptes,
  required Map<String, String> libellesElements,
  required DateTime maintenant,
  Map<String, Object?>? ventilations,
}) {
  String rogne(String s) => s.length <= mobMaxLibelle ? s : '${s.substring(0, mobMaxLibelle - 1)}…';
  return {
    'schema': mobTableauVersion,
    'genere_le': maintenant.toUtc().millisecondsSinceEpoch,
    'instantane': instantane,
    if (ventilations != null) 'ventilations': ventilations,
    'validations': [
      for (final c in comptes.where((c) => (c.enAttente ?? 0) > 0).take(mobMaxFamillesValidation))
        {
          'famille': c.famille,
          'libelle': c.libelle,
          'module': c.module,
          'en_attente': c.enAttente,
          'elements': [
            for (final id in c.ids.take(mobMaxElementsParFamille)) {'id': id, 'libelle': rogne(libellesElements['${c.famille}|$id'] ?? id)}
          ],
        }
    ],
  };
}

final RegExp _reCodeFamille = RegExp(r'^[a-z0-9_]{1,40}$');
final RegExp _reModule = RegExp(r'^[A-Z0-9]{1,8}$');

/// Vérifie STRICTEMENT le message : schéma fermé, instantané conforme à celui du relais (`ikValider`), plafonds. Liste vide : conforme.
List<String> mobValiderTableauDirection(Object? m) {
  final d = <String>[];
  if (m is! Map) return ['message : objet attendu'];
  const permis = {'schema', 'genere_le', 'instantane', 'validations', 'ventilations'};
  for (final k in m.keys) {
    if (!permis.contains(k)) d.add('$k : champ inattendu');
  }
  if (m['schema'] != mobTableauVersion) d.add('schema : version inconnue');
  if (m['genere_le'] is! int || (m['genere_le'] as int) < 0) d.add('genere_le : horodatage entier attendu');
  d.addAll(ikValider(m['instantane']).map((x) => 'instantane.$x'));
  if (m['ventilations'] != null) d.addAll(ventValider(m['ventilations']));
  final v = m['validations'];
  if (v is! List) {
    d.add('validations : liste attendue');
    return d;
  }
  if (v.length > mobMaxFamillesValidation) d.add('validations : plus de $mobMaxFamillesValidation familles');
  for (var i = 0; i < v.length && i < mobMaxFamillesValidation; i++) {
    final f = v[i];
    final c = 'validations[$i]';
    if (f is! Map) {
      d.add('$c : objet attendu');
      continue;
    }
    const pf = {'famille', 'libelle', 'module', 'en_attente', 'elements'};
    for (final k in f.keys) {
      if (!pf.contains(k)) d.add('$c.$k : champ inattendu');
    }
    if (f['famille'] is! String || !_reCodeFamille.hasMatch(f['famille'] as String)) d.add('$c.famille : code de famille attendu');
    if (f['libelle'] is! String || (f['libelle'] as String).length > mobMaxLibelle) d.add('$c.libelle : libellé court attendu');
    if (f['module'] is! String || !_reModule.hasMatch(f['module'] as String)) d.add('$c.module : code de module attendu');
    if (f['en_attente'] is! int || (f['en_attente'] as int) < 0) d.add('$c.en_attente : entier positif attendu');
    final e = f['elements'];
    if (e is! List) {
      d.add('$c.elements : liste attendue');
      continue;
    }
    if (e.length > mobMaxElementsParFamille) d.add('$c.elements : plus de $mobMaxElementsParFamille éléments');
    for (var j = 0; j < e.length && j < mobMaxElementsParFamille; j++) {
      final x = e[j];
      if (x is! Map || x.keys.any((k) => k != 'id' && k != 'libelle')) {
        d.add('$c.elements[$j] : objet {id, libelle} attendu');
        continue;
      }
      if (x['id'] is! String || (x['id'] as String).length > 80) d.add('$c.elements[$j].id : identifiant court attendu');
      if (x['libelle'] is! String || (x['libelle'] as String).length > mobMaxLibelle) d.add('$c.elements[$j].libelle : libellé court attendu');
    }
  }
  return d;
}

/// Décode un message déjà vérifié ([mobValiderTableauDirection] vide).
MobTableauDirection mobDecoderTableauDirection(Map<String, Object?> m) => MobTableauDirection(
      genereLe: DateTime.fromMillisecondsSinceEpoch(m['genere_le'] as int, isUtc: true),
      instantane: (m['instantane'] as Map).cast<String, Object?>(),
      ventilations: m['ventilations'] is Map ? (m['ventilations'] as Map).cast<String, Object?>() : null,
      validations: [
        for (final f in (m['validations'] as List).cast<Map>())
          MobFamilleAValider(
            famille: f['famille'] as String,
            libelle: f['libelle'] as String,
            module: f['module'] as String,
            enAttente: f['en_attente'] as int,
            elements: [for (final e in (f['elements'] as List).cast<Map>()) MobElementAValider(e['id'] as String, e['libelle'] as String)],
          )
      ],
    );

/// Lit une mesure de l'instantané par son chemin (`facturation_mois.montant_facture`) ; `null` : non disponible (jamais zéro).
int? mobLireIndicateur(Map<String, Object?> instantane, String chemin) {
  Object? v = instantane;
  for (final k in chemin.split('.')) {
    if (v is! Map || !v.containsKey(k)) return null;
    v = v[k];
  }
  return v is int ? v : null;
}

/// Le texte d'une mesure : « non disponible » pour `null`, jamais zéro.
String mobFormaterIndicateur(int? v, String format) {
  if (v == null) return 'non disponible';
  return switch (format) {
    'fcfa' => '${nombre(v)} FCFA',
    'pct' => '$v %',
    _ => nombre(v),
  };
}

/// La variation contre l'instantané précédent : `null` si l'une des deux mesures manque. `bon` : la variation est une bonne nouvelle (`null` : on ne juge pas).
({int delta, bool? bon})? mobVariationIndicateur(int? v, int? avant, String sens) {
  if (v == null || avant == null) return null;
  final delta = v - avant;
  final bool? bon = delta == 0 || sens == 'neutre' ? null : (sens == 'hausse' ? delta > 0 : delta < 0);
  return (delta: delta, bon: bon);
}

/// Âge de l'instantané en minutes, et s'il est ancien : au-delà de [seuil] il se dit à l'écran (la mère diffuse toutes les quelques minutes quand elle est joignable).
({int minutes, bool ancien}) mobFraicheurTableau(DateTime genereLe, DateTime maintenant, {Duration seuil = mobTableauAncienApres}) {
  final age = maintenant.difference(genereLe);
  return (minutes: age.isNegative ? 0 : age.inMinutes, ancien: age > seuil);
}

/// La phrase de fraîcheur, avec la date en toutes lettres : « Établi le 23/11/2026 à 14h05 (il y a 12 min) ».
String mobPhraseFraicheur(DateTime genereLe, DateTime maintenant) {
  final l = genereLe.toLocal();
  String d2(int n) => n.toString().padLeft(2, '0');
  final f = mobFraicheurTableau(genereLe, maintenant);
  final heures = f.minutes ~/ Duration.minutesPerHour, jours = f.minutes ~/ Duration.minutesPerDay;
  final age = heures < 1 ? 'il y a ${f.minutes} min' : (jours < 2 ? 'il y a $heures h' : 'il y a $jours j');
  return 'Établi le ${d2(l.day)}/${d2(l.month)}/${l.year} à ${d2(l.hour)}h${d2(l.minute)} ($age)${f.ancien ? ' — ancien : la mère n’a pas répondu depuis' : ''}';
}

/// LE REFUS : la validation d'un élément est un geste réservé qui se pose AU POSTE (rôle, motif, contrôles de la famille). Le téléphone ne la pose pas.
RefusMobile mobRefusValidationAuPoste(String libelleFamille) => RefusMobile(
    'VALIDATION_AU_POSTE',
    'La validation de « $libelleFamille » est un geste réservé qui se pose au poste de la clinique : le téléphone la consulte sans la poser.',
    'La valider au poste, à l’écran « ${mobLibellesEcransDirection['validations']} »');

/// Le refus d'un téléphone dont la publication est suspendue par la clinique : le canal chiffré des téléphones SUIT l'interrupteur de publication (Direction, 23/11/2026). Plus d'instantané ni de
/// validations tant qu'elle est coupée ; la donnée déjà reçue est retirée de l'écran.
const RefusMobile mobRefusPublicationSuspendue = RefusMobile(
    'PUBLICATION_SUSPENDUE',
    'Publication suspendue : la clinique a coupé la publication vers les téléphones. Aucun indicateur ni aucune validation n’est diffusé tant qu’elle l’est.',
    'Attendre la reprise de la publication, ou consulter le poste de la clinique');

/// Le refus d'un téléphone qui n'a encore rien reçu de la mère.
const RefusMobile mobRefusTableauAbsent = RefusMobile(
    'TABLEAU_NON_RECU',
    'Aucun tableau de bord n’a encore été reçu de la clinique : ce téléphone n’a pas d’instantané à afficher.',
    'Se connecter au réseau : la mère le diffuse dès que le téléphone est joignable');
