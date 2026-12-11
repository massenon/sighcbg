/// LES FINITIONS DU MODULE CONFIGURATION (chantier 9, 07/12/2026). Fonctions PURES, partagées par le poste et la mère :
///
///  - les CARACTÉRISTIQUES VERSIONNÉES des fiches du catalogue (acte : durée estimée, catégorie de la cascade des taux d'assurance ; analyse : paillasse, réactif consommé par
///    test, valeurs de référence par sexe et par tranche d'âge). Une modification est une NOUVELLE VERSION DATÉE, ajoutée à [colCaracteristiquesCatalogue] (la mère écrit,
///    ajout seul) ; rien n'est réécrit. Aucune valeur n'est semée : une borne absente reste VIDE et se dit « à valider par le biologiste » ;
///  - le CLASSEMENT des notifications (module et niveau, réglables, datés) ; le rôle destinataire, lui, se LIT dans la matrice (gestes réservés de la fiche de rôle) : il n'a
///    pas de seconde source ici ;
///  - l'HISTORIQUE DES CONNEXIONS d'un utilisateur (registre des sessions, tentatives refusées, journal) : date, poste, réussite ou échec, jamais un secret ;
///  - l'USAGE DES MODULES sur une période (pièces créées, lues au journal d'audit) ;
///  - la DOUCHETTE (préfixe et suffixe retirés d'une lecture).
library;

import '../assurances/ass_regles.dart' show assCategoriesGarantie;
import '../droits/gestes_reserves.dart' show gesteAlertesSeuilStock, gesteAlertesPeremption, gesteAlertesMecefRejet, gesteAlertesBesoinsAValider;
import '../format/format_fr.dart' show iso;

// =============================================================================================================================================
// 1. Les caractéristiques versionnées des fiches du catalogue
// =============================================================================================================================================

/// La collection des versions de caractéristiques (famille R : la mère écrit, ajout seul). NOUVELLE collection, déclarée dans `cfbConfigurationMereVague2`.
const String colCaracteristiquesCatalogue = 'caracteristiquesCatalogue';

/// Les deux fiches du catalogue qui portent des caractéristiques versionnées.
const String cibleCatalogueActe = 'acte';
const String cibleCatalogueAnalyse = 'analyse';

/// Ce que l'écran dit d'une borne de référence absente.
const String borneAValiderBiologiste = 'À valider par le biologiste';

/// Les sexes d'une ligne de valeurs de référence (code, libellé). `tous` = sans distinction. `FE` = femme enceinte (Spécification Laboratoire, 08/12/2026) : la ligne
/// s'applique à une patiente dont la grossesse est en cours à la date de la demande, avant la ligne « Féminin ».
const sexesValeursReference = <(String, String)>[('tous', 'Tous'), ('M', 'Masculin'), ('F', 'Féminin'), ('FE', 'Femme enceinte')];

/// Les champs portés par chaque cible (tout autre champ est ignoré).
const champsCaracteristiquesActe = <String>['dureeMinutes', 'categorieCascade'];
const champsCaracteristiquesAnalyse = <String>['paillasse', 'reactifs', 'valeursReference'];

/// Un refus nommé (code, motif, geste).
class RefusCaracteristiques {
  const RefusCaracteristiques(this.code, this.motif, this.geste);
  final String code, motif, geste;
  @override
  String toString() => '$code : $motif';
}

bool _vide(Object? v) => v == null || (v is String && v.trim().isEmpty) || (v is List && v.isEmpty);
num? _nombre(Object? v) => v is num ? v : (v is String ? num.tryParse(v.trim().replaceAll(',', '.')) : null);
final _jourIso = RegExp(r'^\d{4}-\d{2}-\d{2}$');

/// Les versions d'une fiche ([cible], [code]), actives, de la plus ANCIENNE à la plus récente (date d'effet, puis rang de version).
List<Map<String, Object?>> versionsCaracteristiques(Iterable<Map<String, Object?>> fiches, String cible, String code) {
  final l = [
    for (final f in fiches)
      if (f['statut'] != 'archive' && f['cible'] == cible && '${f['code']}' == code) f
  ];
  l.sort((a, b) {
    final d = '${a['dateEffet']}'.compareTo('${b['dateEffet']}');
    return d != 0 ? d : ((_nombre(a['version']) ?? 0).compareTo(_nombre(b['version']) ?? 0));
  });
  return l;
}

/// La version EN VIGUEUR à [jour] (`AAAA-MM-JJ`), ou `null` : aucune caractéristique n'est encore réglée (rien n'est semé).
Map<String, Object?>? caracteristiquesEnVigueur(Iterable<Map<String, Object?>> fiches, String cible, String code, String jour) {
  Map<String, Object?>? r;
  for (final v in versionsCaracteristiques(fiches, cible, code)) {
    if ('${v['dateEffet']}'.compareTo(jour) <= 0) r = v;
  }
  return r;
}

/// Les champs en vigueur (vides quand rien n'est réglé).
Map<String, Object?> champsEnVigueur(Iterable<Map<String, Object?>> fiches, String cible, String code, String jour) {
  final v = caracteristiquesEnVigueur(fiches, cible, code, jour);
  final c = v?['champs'];
  return c is Map ? c.cast<String, Object?>() : const {};
}

/// Le libellé d'une catégorie de la cascade (catégorie de garantie), ou le code tel quel.
String libelleCategorieCascade(Object? code) {
  for (final (c, l) in assCategoriesGarantie) {
    if (c == code) return l;
  }
  return '${code ?? ''}';
}

/// Une ligne de valeurs de référence normalisée : variable, sexe, âge minimal et maximal (années, borne haute exclue), bornes basse et haute (vides = à valider), unité.
Map<String, Object?> ligneValeurReference(Map<String, Object?> brut) => {
      'variable': '${brut['variable'] ?? ''}'.trim(),
      'sexe': _vide(brut['sexe']) ? 'tous' : '${brut['sexe']}',
      'ageMin': _nombre(brut['ageMin']),
      'ageMax': _nombre(brut['ageMax']),
      'basse': _nombre(brut['basse']),
      'haute': _nombre(brut['haute']),
      if (!_vide(brut['unite'])) 'unite': '${brut['unite']}'.trim(),
      // Les seuils CRITIQUES (valeurs paniques, Spécification Laboratoire, 08/12/2026) : facultatifs, jamais semés ; vides, aucune alerte critique n'est levée.
      if (_nombre(brut['critiqueBasse']) != null) 'critiqueBasse': _nombre(brut['critiqueBasse']),
      if (_nombre(brut['critiqueHaute']) != null) 'critiqueHaute': _nombre(brut['critiqueHaute']),
    };

/// Une borne manque-t-elle ? (Elle se dit alors [borneAValiderBiologiste], jamais zéro.)
bool borneManquante(Map<String, Object?> ligne) => ligne['basse'] == null || ligne['haute'] == null;

/// Le contrôle des champs d'une cible : `null` si tout va, sinon le refus nommé.
RefusCaracteristiques? controlerCaracteristiques(String cible, Map<String, Object?> champs) {
  if (cible == cibleCatalogueActe) {
    final d = champs['dureeMinutes'];
    if (!_vide(d)) {
      final n = _nombre(d);
      if (n == null || n <= 0 || n != n.roundToDouble()) {
        return const RefusCaracteristiques('DUREE_INVALIDE', 'La durée estimée doit être un nombre entier de minutes, supérieur à zéro.', 'Saisir la durée en minutes, ou la laisser vide.');
      }
    }
    final cat = champs['categorieCascade'];
    if (!_vide(cat) && !assCategoriesGarantie.any((x) => x.$1 == cat)) {
      return RefusCaracteristiques('CATEGORIE_INCONNUE', 'La catégorie « $cat » n’est pas une catégorie de garantie existante.', 'Choisir une catégorie dans la liste.');
    }
    return null;
  }
  if (cible == cibleCatalogueAnalyse) {
    final reactifs = champs['reactifs'];
    if (reactifs is List) {
      for (final r in reactifs) {
        final m = r is Map ? r : const {};
        if (_vide(m['produitId'])) return const RefusCaracteristiques('REACTIF_ABSENT', 'Un réactif consommé doit désigner un produit du stock.', 'Choisir le réactif dans la liste.');
        final q = _nombre(m['quantiteParTest']);
        if (q == null || q <= 0) {
          return const RefusCaracteristiques('REACTIF_QUANTITE_INVALIDE', 'La quantité de réactif consommée par test doit être supérieure à zéro.', 'Saisir la quantité par test (ex. 0,5).');
        }
      }
    }
    final refs = champs['valeursReference'];
    if (refs is List) {
      final lignes = [for (final r in refs) if (r is Map) ligneValeurReference(r.cast<String, Object?>())];
      for (final l in lignes) {
        if ('${l['variable']}'.isEmpty) return const RefusCaracteristiques('VARIABLE_ABSENTE', 'Chaque ligne de valeurs de référence nomme sa variable.', 'Choisir la variable.');
        if (!sexesValeursReference.any((s) => s.$1 == l['sexe'])) {
          return const RefusCaracteristiques('SEXE_INCONNU', 'Le sexe d’une ligne est « Tous », « Masculin », « Féminin » ou « Femme enceinte ».', 'Choisir le sexe.');
        }
        final cb = l['critiqueBasse'] as num?, ch = l['critiqueHaute'] as num?;
        if ((cb != null && l['basse'] != null && cb > (l['basse'] as num)) || (ch != null && l['haute'] != null && ch < (l['haute'] as num)) || (cb != null && ch != null && cb >= ch)) {
          return const RefusCaracteristiques('SEUIL_CRITIQUE_INCOHERENT', 'Un seuil critique se place hors de la plage de référence : critique bas sous la borne basse, critique haut au-dessus de la borne haute.',
              'Corriger le seuil critique, ou le laisser vide (aucune alerte critique).');
        }
        final a = l['ageMin'] as num?, b = l['ageMax'] as num?;
        if ((a != null && a < 0) || (b != null && b < 0)) return const RefusCaracteristiques('AGE_INVALIDE', 'Un âge ne peut pas être négatif.', 'Corriger la tranche d’âge.');
        if (a != null && b != null && a >= b) {
          return const RefusCaracteristiques('TRANCHE_INVALIDE', 'L’âge minimal doit être inférieur à l’âge maximal.', 'Corriger la tranche d’âge (l’âge maximal est exclu).');
        }
        final lo = l['basse'] as num?, hi = l['haute'] as num?;
        if (lo != null && hi != null && lo > hi) {
          return const RefusCaracteristiques('BORNES_INVERSEES', 'La borne basse dépasse la borne haute.', 'Corriger les bornes, ou en laisser une vide (à valider par le biologiste).');
        }
      }
      // Deux lignes de la même variable et du même sexe ne se chevauchent pas : une valeur trouverait deux références.
      for (var i = 0; i < lignes.length; i++) {
        for (var j = i + 1; j < lignes.length; j++) {
          final x = lignes[i], y = lignes[j];
          if (x['variable'] != y['variable'] || x['sexe'] != y['sexe']) continue;
          final xa = (x['ageMin'] as num?) ?? 0, ya = (y['ageMin'] as num?) ?? 0;
          final xb = (x['ageMax'] as num?) ?? double.infinity, yb = (y['ageMax'] as num?) ?? double.infinity;
          if (xa < yb && ya < xb) {
            return RefusCaracteristiques('TRANCHES_CHEVAUCHANTES', 'Deux tranches d’âge de la variable « ${x['variable']} » se chevauchent pour le même sexe.',
                'Ajuster les âges : l’âge maximal d’une tranche est l’âge minimal de la suivante.');
          }
        }
      }
    }
    return null;
  }
  return RefusCaracteristiques('CIBLE_INCONNUE', 'Fiche « $cible » sans caractéristiques versionnées.', 'Ouvrir une fiche acte ou analyse.');
}

/// Normalise les champs d'une cible (seuls les champs connus, vides retirés).
Map<String, Object?> normaliserCaracteristiques(String cible, Map<String, Object?> champs) {
  final noms = cible == cibleCatalogueActe ? champsCaracteristiquesActe : champsCaracteristiquesAnalyse;
  final out = <String, Object?>{};
  for (final n in noms) {
    final v = champs[n];
    if (_vide(v)) continue;
    switch (n) {
      case 'dureeMinutes':
        out[n] = _nombre(v)?.toInt();
      case 'valeursReference':
        out[n] = [for (final r in v as List) if (r is Map) ligneValeurReference(r.cast<String, Object?>())];
      case 'reactifs':
        out[n] = [
          for (final r in v as List)
            if (r is Map) {'produitId': '${r['produitId']}', 'quantiteParTest': _nombre(r['quantiteParTest']), if (!_vide(r['unite'])) 'unite': '${r['unite']}'}
        ];
      default:
        out[n] = v is String ? v.trim() : v;
    }
  }
  return out;
}

bool _egaux(Object? a, Object? b) {
  if (a is Map && b is Map) return a.length == b.length && a.keys.every((k) => b.containsKey(k) && _egaux(a[k], b[k]));
  if (a is List && b is List) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (!_egaux(a[i], b[i])) return false;
    }
    return true;
  }
  return a == b;
}

/// LA NOUVELLE VERSION DATÉE d'une fiche : à AJOUTER à [colCaracteristiquesCatalogue], jamais une réécriture. Refus nommés : date d'effet invalide ou passée (une version ne
/// remonte pas le temps : les pièces émises gardent leurs caractéristiques), motif absent, champs invalides, rien de changé par rapport à la version en vigueur à cette date.
({Map<String, Object?>? fiche, RefusCaracteristiques? refus}) nouvelleVersionCaracteristiques({
  required Iterable<Map<String, Object?>> fiches,
  required String cible,
  required String code,
  required Map<String, Object?> champs,
  required String dateEffet,
  required String auteur,
  required String motif,
  required DateTime aujourdhui,
  String? libelle,
}) {
  if (code.trim().isEmpty) return (fiche: null, refus: const RefusCaracteristiques('CODE_ABSENT', 'La fiche n’a pas de code.', 'Ouvrir une fiche du catalogue.'));
  if (!_jourIso.hasMatch(dateEffet) || DateTime.tryParse(dateEffet) == null) {
    return (fiche: null, refus: const RefusCaracteristiques('DATE_EFFET_INVALIDE', 'La date d’effet est invalide.', 'Choisir une date d’effet.'));
  }
  if (dateEffet.compareTo(iso(aujourdhui)) < 0) {
    return (
      fiche: null,
      refus: const RefusCaracteristiques('DATE_EFFET_PASSEE', 'Une nouvelle version ne prend pas effet dans le passé : les pièces déjà émises gardent leurs caractéristiques.',
          'Choisir aujourd’hui ou une date à venir.')
    );
  }
  if (motif.trim().isEmpty) return (fiche: null, refus: const RefusCaracteristiques('MOTIF_OBLIGATOIRE', 'Le motif de la modification est obligatoire.', 'Dire pourquoi la fiche change.'));
  final refus = controlerCaracteristiques(cible, champs);
  if (refus != null) return (fiche: null, refus: refus);
  final propres = normaliserCaracteristiques(cible, champs);
  final avant = champsEnVigueur(fiches, cible, code, dateEffet);
  if (_egaux(propres, avant)) {
    return (fiche: null, refus: const RefusCaracteristiques('CARACTERISTIQUES_INCHANGEES', 'Rien ne change par rapport à la version en vigueur à cette date.', 'Modifier au moins une valeur.'));
  }
  final versions = versionsCaracteristiques(fiches, cible, code);
  final rang = versions.fold<int>(0, (m, v) => ((_nombre(v['version']) ?? 0).toInt() > m ? (_nombre(v['version']) ?? 0).toInt() : m)) + 1;
  return (
    fiche: {
      'id': 'CAR-$cible-$code-$rang',
      'cible': cible,
      'code': code,
      if (libelle != null && libelle.trim().isNotEmpty) 'libelle': libelle.trim(),
      'version': rang,
      'dateEffet': dateEffet,
      'champs': propres,
      'motif': motif.trim(),
      'auteur': auteur,
      'creeLe': aujourdhui.toIso8601String(),
      'statut': 'actif',
    },
    refus: null
  );
}

/// La ligne de référence qui s'applique à une valeur : même variable, le sexe exact l'emporte sur « Tous », l'âge (années) dans [ageMin, ageMax[. `null` sans ligne.
/// [enceinte] (patiente, grossesse en cours à la date) : une ligne « Femme enceinte » l'emporte sur « Féminin », qui l'emporte sur « Tous ».
Map<String, Object?>? valeurReferencePour(Iterable<Object?> lignes, {required String variable, String? sexe, num? ageAnnees, bool enceinte = false}) {
  Map<String, Object?>? tous, propre;
  for (final b in lignes) {
    if (b is! Map) continue;
    final l = ligneValeurReference(b.cast<String, Object?>());
    if (l['variable'] != variable) continue;
    final a = l['ageMin'] as num?, z = l['ageMax'] as num?;
    if (ageAnnees != null && ((a != null && ageAnnees < a) || (z != null && ageAnnees >= z))) continue;
    if (ageAnnees == null && (a != null || z != null)) continue;
    if (enceinte && sexe == 'F' && l['sexe'] == 'FE') return l;
    if (sexe != null && l['sexe'] == sexe) propre ??= l;
    if (l['sexe'] == 'tous') tous ??= l;
  }
  return propre ?? tous;
}

/// LA VARIABLE AU PATIENT (branchement de la saisie des résultats, 07/12/2026) : [variableAuDate] (bornes de la variable ou du lot en service à la date de la demande) dont
/// chaque borne RÉGLÉE pour le sexe et la tranche d'âge du patient (fiche analyse [analyseCode], version en vigueur à [jour]) prend la place ; une borne non réglée garde
/// l'ancienne valeur. Rien n'est inventé. `aValider` : une ligne existe pour ce patient mais l'une de ses bornes est vide (« à valider par le biologiste »). `ajustee` : au moins une
/// borne vient de la ligne (la règle textuelle de la variable ne s'affiche alors plus : elle décrirait l'ancienne borne).
({Map<String, Object?> variable, bool ajustee, bool aValider}) variableAuPatient(Map<String, Object?> variableAuDate,
    {required Iterable<Map<String, Object?>> caracteristiques, Object? analyseCode, String? sexe, num? ageAnnees, required String jour, bool enceinte = false}) {
  final code = '${analyseCode ?? ''}'.trim();
  if (code.isEmpty) return (variable: variableAuDate, ajustee: false, aValider: false);
  final lignes = champsEnVigueur(caracteristiques, cibleCatalogueAnalyse, code, jour)['valeursReference'];
  if (lignes is! List || lignes.isEmpty) return (variable: variableAuDate, ajustee: false, aValider: false);
  final l = valeurReferencePour(lignes, variable: '${variableAuDate['code']}', sexe: sexe, ageAnnees: ageAnnees, enceinte: enceinte);
  if (l == null) return (variable: variableAuDate, ajustee: false, aValider: false);
  final basse = l['basse'], haute = l['haute'];
  final ajustee = basse != null || haute != null;
  return (
    variable: {
      ...variableAuDate,
      if (basse != null) 'min': basse,
      if (haute != null) 'max': haute,
      if (ajustee) 'regle': null,
      // Les seuils critiques de la ligne (Spécification Laboratoire, 08/12/2026) : lus par `laboDrapeau`.
      if (l['critiqueBasse'] != null) 'critiqueMin': l['critiqueBasse'],
      if (l['critiqueHaute'] != null) 'critiqueMax': l['critiqueHaute'],
      if (l['sexe'] == 'FE') 'referenceGrossesse': true,
    },
    ajustee: ajustee,
    aValider: borneManquante(l),
  );
}

/// Le texte d'une tranche d'âge (« 0 à 5 ans », « 18 ans et plus », « tout âge »).
String texteTrancheAge(Object? ageMin, Object? ageMax) {
  final a = _nombre(ageMin), b = _nombre(ageMax);
  String n(num x) => x == x.roundToDouble() ? '${x.toInt()}' : '$x'.replaceAll('.', ',');
  if (a == null && b == null) return 'tout âge';
  if (b == null) return '${n(a!)} ans et plus';
  if (a == null) return 'moins de ${n(b)} ans';
  return '${n(a)} à ${n(b)} ans';
}

/// Le texte d'une borne : le nombre, ou [borneAValiderBiologiste].
String texteBorne(Object? v) {
  final n = _nombre(v);
  if (n == null) return borneAValiderBiologiste;
  return n == n.roundToDouble() ? '${n.toInt()}' : '$n'.replaceAll('.', ',');
}

/// La catégorie de la cascade RÉGLÉE pour l'acte [code] à [jour] (date de la pièce), ou `null` : la caisse déduit alors la catégorie (`categorieLigne`). Une catégorie qui
/// n'est plus une catégorie de garantie connue est ignorée.
String? categorieCascadeReglee(Iterable<Map<String, Object?>> fiches, String code, String jour) {
  final c = champsEnVigueur(fiches, cibleCatalogueActe, code, jour)['categorieCascade'];
  return c is String && c.isNotEmpty && assCategoriesGarantie.any((x) => x.$1 == c) ? c : null;
}

/// Les champs à reprendre pour DUPLIQUER une fiche (« Dupliquer ») : les caractéristiques en vigueur, sans l'historique.
Map<String, Object?> champsADupliquer(Iterable<Map<String, Object?>> fiches, String cible, String code, String jour) => {...champsEnVigueur(fiches, cible, code, jour)};

// =============================================================================================================================================
// 2. Le classement des notifications (module, niveau)
// =============================================================================================================================================

/// Les trois niveaux d'une notification (code, libellé), et la priorité du centre de notifications qui leur répond.
const niveauxNotification = <(String, String)>[('info', 'Information'), ('avertissement', 'Avertissement'), ('bloquante', 'Alerte bloquante')];

/// La priorité du centre (`information`, `important`, `critique`) d'un niveau ; `null` = la source décide (aucun niveau réglé).
String? prioriteDuNiveau(Object? niveau) => switch (niveau) { 'info' => 'information', 'avertissement' => 'important', 'bloquante' => 'critique', _ => null };

/// Le libellé d'un niveau ; vide = « Selon la source ».
String libelleNiveauNotification(Object? niveau) {
  for (final (c, l) in niveauxNotification) {
    if (c == niveau) return l;
  }
  return 'Selon la source';
}

/// Les événements du paramétrage que le CENTRE DE NOTIFICATIONS produit déjà, par source (la même table que la file des modales d'alerte) : seuls ceux-là reçoivent le niveau réglé.
const evenementNotificationDeSource = <String, String>{
  'stock_seuil': 'rupture',
  'lots_peremption': 'peremption',
  'mecef_rejet': 'mecef',
  'a_valider_besoins': 'commande',
};

/// Le GESTE RÉSERVÉ qui route chaque événement produit (la source le porte au centre) : le rôle destinataire est celui qui détient ce geste à sa fiche de rôle. Une seule source
/// (décision du 16/11/2026, « aucune liste de rôles écrite ici ») : le paramétrage des notifications le LIT, il ne le règle pas.
const gesteDestinataireDeLEvenement = <String, String>{
  'rupture': gesteAlertesSeuilStock,
  'peremption': gesteAlertesPeremption,
  'mecef': gesteAlertesMecefRejet,
  'commande': gesteAlertesBesoinsAValider,
};

/// Le réglage (collection `reglages`) qui garde l'historique du classement des notifications.
const String idReglageClassementNotifications = 'notificationsClassement';

/// Le classement EN VIGUEUR d'un événement à [jour] : `{module, niveau}` (champs absents = défaut). L'historique est une liste DATÉE par événement, à laquelle on AJOUTE.
Map<String, Object?> classementNotification(Object? historique, String evenement, String jour) {
  final h = historique is Map ? historique[evenement] : null;
  if (h is! List) return const {};
  Map<String, Object?> r = const {};
  final l = [for (final x in h) if (x is Map) x.cast<String, Object?>()]..sort((a, b) => '${a['dateEffet']}'.compareTo('${b['dateEffet']}'));
  for (final v in l) {
    if ('${v['dateEffet']}'.compareTo(jour) <= 0) r = v;
  }
  return r;
}

/// AJOUTE une version datée du classement d'un événement à l'historique ; rend le nouvel historique (l'ancien n'est jamais réécrit). Refus nommé si le niveau est inconnu.
({Map<String, Object?>? historique, RefusCaracteristiques? refus}) classerNotification(Object? historique, String evenement,
    {String? module, String? niveau, required String dateEffet, required String auteur}) {
  if (niveau != null && niveau.isNotEmpty && prioriteDuNiveau(niveau) == null) {
    return (historique: null, refus: RefusCaracteristiques('NIVEAU_INCONNU', 'Le niveau « $niveau » n’existe pas.', 'Choisir Information, Avertissement ou Alerte bloquante.'));
  }
  final base = historique is Map ? historique.cast<String, Object?>() : <String, Object?>{};
  final avant = base[evenement] is List ? List<Object?>.from(base[evenement] as List) : <Object?>[];
  final courant = classementNotification(base, evenement, dateEffet);
  if ((courant['module'] ?? '') == (module ?? '') && (courant['niveau'] ?? '') == (niveau ?? '')) {
    return (historique: null, refus: const RefusCaracteristiques('CLASSEMENT_INCHANGE', 'Le module et le niveau sont déjà ceux-là.', 'Modifier le module ou le niveau.'));
  }
  return (
    historique: {
      ...base,
      evenement: [
        ...avant,
        {'module': module ?? '', 'niveau': niveau ?? '', 'dateEffet': dateEffet, 'auteur': auteur}
      ]
    },
    refus: null
  );
}

// =============================================================================================================================================
// 3. L'historique des connexions d'un utilisateur
// =============================================================================================================================================

/// Une connexion : date, poste, réussite, motif (d'un échec). Jamais de mot de passe ni de jeton : ces champs ne sont pas lus.
class ConnexionUtilisateur {
  const ConnexionUtilisateur({required this.date, required this.poste, required this.reussie, this.motif = '', required this.source});
  final String date, poste, motif, source;
  final bool reussie;
}

/// L'HISTORIQUE DES CONNEXIONS de [identifiant] : le registre des sessions (réussites, avec le poste), les tentatives refusées (`tentativesConnexion`) et le journal
/// (« Connexion », « Connexion refusée »), sans doublon (une entrée du journal à la même minute qu'une session ou qu'une tentative est la même connexion). Le plus récent d'abord.
List<ConnexionUtilisateur> historiqueConnexions({
  required String identifiant,
  Iterable<Map<String, Object?>> sessions = const [],
  Iterable<Map<String, Object?>> tentatives = const [],
  Iterable<Map<String, Object?>> audit = const [],
}) {
  final id = identifiant.trim();
  if (id.isEmpty) return const [];
  String minute(Object? d) {
    final s = '${d ?? ''}';
    return s.length >= 16 ? s.substring(0, 16) : s;
  }

  final out = <ConnexionUtilisateur>[];
  final vues = <String>{};
  for (final s in sessions) {
    if ('${s['identifiant']}' != id || _vide(s['debut'])) continue;
    out.add(ConnexionUtilisateur(date: '${s['debut']}', poste: '${s['poste'] ?? ''}', reussie: true, source: 'Registre des sessions'));
    vues.add('ok@${minute(s['debut'])}');
  }
  for (final t in tentatives) {
    if ('${t['identifiant']}' != id || _vide(t['horodatage'])) continue;
    out.add(ConnexionUtilisateur(date: '${t['horodatage']}', poste: '${t['poste'] ?? ''}', reussie: false, motif: '${t['motif'] ?? ''}', source: 'Tentatives refusées'));
    vues.add('ko@${minute(t['horodatage'])}');
  }
  for (final a in audit) {
    if ('${a['reference']}' != id || _vide(a['dateHeure'])) continue;
    final action = '${a['action']}';
    final ok = action == 'Connexion';
    if (!ok && action != 'Connexion refusée') continue;
    final cle = '${ok ? 'ok' : 'ko'}@${minute(a['dateHeure'])}';
    if (vues.contains(cle)) continue;
    vues.add(cle);
    final apres = a['apres'];
    out.add(ConnexionUtilisateur(
        date: '${a['dateHeure']}',
        poste: '${a['poste'] ?? ''}',
        reussie: ok,
        motif: ok ? '' : '${apres is Map ? apres['motif'] ?? '' : ''}',
        source: 'Journal d’audit'));
  }
  out.sort((a, b) => b.date.compareTo(a.date));
  return out;
}

// =============================================================================================================================================
// 4. L'usage des modules sur une période
// =============================================================================================================================================

/// Les actions du journal qui CRÉENT une pièce.
const actionsCreationPiece = <String>{'Création'};

/// Les pièces créées par module, entre [du] et [au] (jours `AAAA-MM-JJ`, inclus), lues au journal d'audit. Les ouvertures d'écran ne sont pas journalisées : elles ne se
/// comptent pas ici (l'écran le dit).
Map<String, int> piecesCreeesParModule(Iterable<Map<String, Object?>> audit, {required String du, required String au}) {
  final out = <String, int>{};
  for (final a in audit) {
    final j = '${a['dateHeure'] ?? ''}';
    if (j.length < 10) continue;
    final d = j.substring(0, 10);
    if (d.compareTo(du) < 0 || d.compareTo(au) > 0) continue;
    if (!actionsCreationPiece.contains(a['action'])) continue;
    final m = '${a['module'] ?? ''}'.trim();
    if (m.isEmpty) continue;
    out[m] = (out[m] ?? 0) + 1;
  }
  return out;
}

/// La date de la plus ancienne entrée du journal (le journal du poste est plafonné : avant elle, rien ne se compte), ou `null`.
String? debutDuJournal(Iterable<Map<String, Object?>> audit) {
  String? d;
  for (final a in audit) {
    final j = '${a['dateHeure'] ?? ''}';
    if (j.length < 10) continue;
    if (d == null || j.compareTo(d) < 0) d = j;
  }
  return d?.substring(0, 10);
}

// =============================================================================================================================================
// 5. La douchette
// =============================================================================================================================================

/// Retire le [prefixe] et le [suffixe] réglés d'une lecture de douchette. Refus nommé si la lecture ne les porte pas (la douchette n'est alors pas réglée comme le poste le
/// croit).
({String? code, RefusCaracteristiques? refus}) lireDouchette(String lu, {String prefixe = '', String suffixe = ''}) {
  var s = lu.replaceAll(RegExp(r'[\r\n]+$'), '');
  if (prefixe.isNotEmpty) {
    if (!s.startsWith(prefixe)) {
      return (code: null, refus: const RefusCaracteristiques('PREFIXE_ABSENT', 'La lecture ne commence pas par le préfixe réglé.', 'Vérifier le préfixe programmé dans la douchette.'));
    }
    s = s.substring(prefixe.length);
  }
  if (suffixe.isNotEmpty) {
    if (!s.endsWith(suffixe)) {
      return (code: null, refus: const RefusCaracteristiques('SUFFIXE_ABSENT', 'La lecture ne se termine pas par le suffixe réglé.', 'Vérifier le suffixe programmé dans la douchette.'));
    }
    s = s.substring(0, s.length - suffixe.length);
  }
  if (s.trim().isEmpty) return (code: null, refus: const RefusCaracteristiques('LECTURE_VIDE', 'La lecture ne contient aucun code.', 'Scanner de nouveau.'));
  return (code: s.trim(), refus: null);
}
