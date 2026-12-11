/// LES VENTILATIONS NON NOMINATIVES DU PILOTAGE (Direction, 23/11/2026) : de quoi piloter, sans une donnée de patient.
///
/// Amendement de l'ADR-0007 : ces ventilations complètent l'instantané d'agrégats de la clinique, mais elles ne voyagent QUE par le canal chiffré de bout en bout des téléphones de la
/// Direction (message `tableau_direction`, `mobConstruireTableauDirection`). Le flux EN CLAIR vers le relais (`ikCalculer`, schéma fermé du relais) n'est pas élargi : le relais reste
/// inchangé et opaque. Le calculateur est pur : il lit les mêmes fiches que `ikCalculer` (`IkEntree`) et ne sait pas l'heure.
///
/// Ce qui sort : des CODES (mode de paiement, catégorie de prestation, service, catégorie de produit : forme imposée `^[a-z0-9_]{1,40}$`, jamais un libellé libre, jamais un nom) et des
/// NOMBRES. Quatre ventilations : les recettes par mode de paiement et par catégorie (7 et 30 jours), la fréquentation par service (7 et 30 jours), les créances par tranche d'ancienneté, les
/// stocks critiques par catégorie de produit (comptes seulement).
///
/// RÈGLE DE CLOISONNEMENT NOMMÉE [ventRegleCloisonnement] (`RG13_PETIT_EFFECTIF`) : JAMAIS un effectif inférieur à [ventSeuilPetitEffectif] (5) n'est affiché ni publié. Une ligne dont
/// l'effectif est inférieur au seuil est REGROUPÉE dans « autres » ; si « autres » est encore sous le seuil, sa mesure vaut `null` (masquée). Un montant n'est publié que si le nombre
/// de pièces qui le composent atteint le seuil. Un compte nul est lui aussi sous le seuil : masqué. « Masqué » n'est jamais zéro.
library;

import 'indicateurs_clinique.dart' show IkEntree;

/// Le seuil de petits effectifs (graine : le même nombre à la mère, au téléphone et dans les tests ; une valeur plus haute est permise, jamais plus basse).
const int ventSeuilPetitEffectif = 5;

/// Le nom de la règle de cloisonnement (RG-13) qui masque les petits effectifs.
const String ventRegleCloisonnement = 'RG13_PETIT_EFFECTIF';

/// Au plus ce nombre de lignes par ventilation (le message reste de petite taille).
const int ventMaxLignes = 12;

/// Le code du regroupement des lignes sous le seuil.
const String ventCodeAutres = 'autres';

/// Les tranches d'ancienneté des créances, de la plus récente à la plus ancienne.
const List<String> ventTranches = ['t0_30', 't31_60', 't61_90', 't90_plus'];

const Map<String, String> _libelles = {
  'especes': 'Espèces',
  'tpe': 'Carte bancaire (TPE)',
  'mobile_money': 'Mobile money',
  'cheque': 'Chèque',
  'virement': 'Virement',
  'assurance': 'Assurance',
  'non_precise': 'Mode non précisé',
  'sans_service': 'Sans service renseigné',
  'sans_categorie': 'Sans catégorie',
  ventCodeAutres: 'Autres (petits effectifs regroupés)',
  't0_30': '0 à 30 jours',
  't31_60': '31 à 60 jours',
  't61_90': '61 à 90 jours',
  't90_plus': 'Plus de 90 jours',
  'medicament': 'Médicaments',
  'conso_medical': 'Consommables médicaux',
  'conso_labo': 'Consommables de laboratoire',
  'reactif': 'Réactifs',
  'fourniture': 'Fournitures',
  'entretien': 'Entretien',
  'petit_materiel': 'Petit matériel',
  'medecine_travail': 'Médecine du travail',
  'fiche_aptitude': 'Fiches d’aptitude',
  'consultation': 'Consultations',
  'acte': 'Actes',
  'analyse': 'Analyses',
  'imagerie': 'Imagerie',
  'chirurgie': 'Chirurgie',
  'maternite': 'Maternité',
  'hospitalisation': 'Hospitalisation',
  'soin': 'Soins',
  'vitamine': 'Vitamines',
  'autre': 'Autre',
};

/// Le libellé d'un code de ventilation : celui qu'on connaît, sinon le code lui-même en clair (« medecine_travail » → « Medecine travail »). Jamais un libellé reçu en clair.
String ventLibelle(String code) {
  final l = _libelles[code];
  if (l != null) return l;
  final t = code.replaceAll('_', ' ');
  return t.isEmpty ? code : '${t[0].toUpperCase()}${t.substring(1)}';
}

final RegExp _reCodeVent = RegExp(r'^[a-z0-9_]{1,40}$');
final RegExp _reDate = RegExp(r'^\d{4}-\d{2}-\d{2}$');

const Map<String, String> _accents = {'à': 'a', 'â': 'a', 'ä': 'a', 'é': 'e', 'è': 'e', 'ê': 'e', 'ë': 'e', 'î': 'i', 'ï': 'i', 'ô': 'o', 'ö': 'o', 'ù': 'u', 'û': 'u', 'ü': 'u', 'ç': 'c'};

/// Un code de forme imposée tiré d'une valeur de fiche ; `repli` quand la valeur n'en donne aucun.
String _code(Object? v, String repli) {
  if (v is! String) return repli;
  var s = v.trim().toLowerCase();
  s = [for (final r in s.runes) _accents[String.fromCharCode(r)] ?? String.fromCharCode(r)].join();
  s = s.replaceAll(RegExp(r'[^a-z0-9]+'), '_').replaceAll(RegExp(r'^_+|_+$'), '');
  if (s.length > 40) s = s.substring(0, 40);
  return _reCodeVent.hasMatch(s) ? s : repli;
}

String _deuxChiffres(int n) => n.toString().padLeft(2, '0');
String _jour(DateTime d) => '${d.year.toString().padLeft(4, '0')}-${_deuxChiffres(d.month)}-${_deuxChiffres(d.day)}';

String? _dateDe(Object? v) {
  if (v is! String || v.length < 10) return null;
  final j = v.substring(0, 10);
  return _reDate.hasMatch(j) ? j : null;
}

int _montant(Object? v) => v is num && v.isFinite ? v.round() : 0;

/// Une ligne de ventilation en cours de construction : le nombre de pièces et le montant.
class _Cellule {
  int nb = 0;
  int montant = 0;
}

/// Applique la règle de cloisonnement à des cellules par code : les lignes sous le seuil sont regroupées dans « autres », qui est masqué (mesures `null`) s'il est encore sous le seuil.
/// [avecMontant] : le montant accompagne le nombre. Rend au plus [ventMaxLignes] lignes, les plus fortes d'abord, « autres » en dernier.
List<Map<String, Object?>> _cloisonner(Map<String, _Cellule> cellules, {required bool avecMontant}) {
  final grandes = cellules.entries.where((e) => e.value.nb >= ventSeuilPetitEffectif).toList()
    ..sort((a, b) {
      final c = b.value.nb.compareTo(a.value.nb);
      return c != 0 ? c : a.key.compareTo(b.key);
    });
  final petites = cellules.entries.where((e) => e.value.nb < ventSeuilPetitEffectif && e.value.nb > 0).toList();
  final autres = _Cellule()
    ..nb = petites.fold(0, (a, e) => a + e.value.nb)
    ..montant = petites.fold(0, (a, e) => a + e.value.montant);
  final lignes = <Map<String, Object?>>[];
  Map<String, Object?> ligne(String code, _Cellule c, bool visible) => {
        'code': code,
        'nb': visible ? c.nb : null,
        if (avecMontant) 'montant': visible ? c.montant : null,
      };
  for (final e in grandes.take(ventMaxLignes - 1)) {
    lignes.add(ligne(e.key, e.value, true));
  }
  // Ce qui ne tient pas dans le plafond rejoint « autres » (jamais perdu en silence).
  for (final e in grandes.skip(ventMaxLignes - 1)) {
    autres
      ..nb += e.value.nb
      ..montant += e.value.montant;
  }
  if (autres.nb > 0) lignes.add(ligne(ventCodeAutres, autres, autres.nb >= ventSeuilPetitEffectif));
  return lignes;
}

/// Calcule les ventilations. Une collection que la mère n'a jamais reçue donne une ventilation `null` (« non disponible »), jamais zéro.
Map<String, Object?> ventCalculer(IkEntree e) {
  final c = e.collections;
  final auj = _jour(e.maintenant);
  final j7 = _jour(DateTime(e.maintenant.year, e.maintenant.month, e.maintenant.day - 6));
  final j30 = _jour(DateTime(e.maintenant.year, e.maintenant.month, e.maintenant.day - 29));
  final limitePeremption = _jour(DateTime(e.maintenant.year, e.maintenant.month, e.maintenant.day + e.joursPeremption));
  bool dans(String? d, String debut) => d != null && d.compareTo(debut) >= 0 && d.compareTo(auj) <= 0;

  final factures = c['factures']?.where((f) => f['proforma'] != true && (f['statut'] ?? 'actif') == 'actif').toList();

  // --- recettes : par mode (règlement le plus récent de chaque facture) et par catégorie (lignes réglées) ---
  Map<String, Object?>? recettes(String debut) {
    if (factures == null) return null;
    final modes = <String, _Cellule>{}, categories = <String, _Cellule>{};
    for (final f in factures) {
      final dr = f['dernierReglement'];
      final date = (dr is Map ? _dateDe(dr['date']) : null) ?? _dateDe(f['date']);
      final montant = dr is Map && dr['montant'] is num ? _montant(dr['montant']) : _montant(f['montantPaye']);
      if (montant > 0 && dans(date, debut)) {
        final m = modes.putIfAbsent(_code(dr is Map ? dr['mode'] ?? f['modePaiement'] : f['modePaiement'], 'non_precise'), _Cellule.new);
        m
          ..nb += 1
          ..montant += montant;
      }
      for (final l in (f['lignes'] is List ? f['lignes'] as List : const [])) {
        if (l is! Map) continue;
        final regle = _montant(l['montantRegle']);
        final dl = _dateDe(l['payeLe']) ?? _dateDe(f['date']);
        if (regle > 0 && dans(dl, debut)) {
          categories.putIfAbsent(_code(l['categorie'], 'sans_categorie'), _Cellule.new)
            ..nb += 1
            ..montant += regle;
        }
      }
    }
    return {'modes': _cloisonner(modes, avecMontant: true), 'categories': _cloisonner(categories, avecMontant: true)};
  }

  // --- fréquentation par service : les consultations de la période, par spécialité ---
  List<Map<String, Object?>>? frequentation(String debut) {
    final consultations = c['consultations'];
    if (consultations == null) return null;
    final par = <String, _Cellule>{};
    for (final x in consultations) {
      if ((x['statut'] ?? 'actif') != 'actif' || !dans(_dateDe(x['date']), debut)) continue;
      par.putIfAbsent(_code(x['specialite'], 'sans_service'), _Cellule.new).nb += 1;
    }
    return _cloisonner(par, avecMontant: false);
  }

  // --- créances par tranche d'ancienneté : le reste dû des factures émises ---
  List<Map<String, Object?>>? creances() {
    if (factures == null) return null;
    final par = <String, _Cellule>{};
    final ref = DateTime.utc(e.maintenant.year, e.maintenant.month, e.maintenant.day);
    for (final f in factures) {
      final reste = f['reliquat'] is num ? _montant(f['reliquat']) : (_montant(f['montantTTC']) - _montant(f['montantPaye']) - _montant(f['partAssurance']) - _montant(f['partPersonnel'])).clamp(0, 1 << 52).toInt();
      final d = _dateDe(f['date']);
      if (reste <= 0 || d == null) continue;
      final p = d.split('-').map(int.parse).toList();
      final age = ref.difference(DateTime.utc(p[0], p[1], p[2])).inDays;
      final tranche = age <= 30 ? 't0_30' : (age <= 60 ? 't31_60' : (age <= 90 ? 't61_90' : 't90_plus'));
      par.putIfAbsent(tranche, _Cellule.new)
        ..nb += 1
        ..montant += reste;
    }
    // Les tranches gardent leur ordre ; une tranche sous le seuil est masquée telle quelle (pas de regroupement entre âges : il fausserait la lecture).
    return [
      for (final t in ventTranches)
        if (par.containsKey(t))
          {
            'code': t,
            'nb': par[t]!.nb >= ventSeuilPetitEffectif ? par[t]!.nb : null,
            'montant': par[t]!.nb >= ventSeuilPetitEffectif ? par[t]!.montant : null,
          }
    ];
  }

  // --- stocks critiques par catégorie de produit : des COMPTES (articles sous leur seuil, lots proches de la péremption, lots périmés) ---
  List<Map<String, Object?>>? stocks() {
    final produits = c['produits'], lots = c['lots'];
    if (produits == null) return null;
    final categorieDe = <String, String>{};
    final sous = <String, int>{}, proches = <String, int>{}, perimes = <String, int>{};
    for (final p in produits) {
      final cat = _code(p['categorie'], 'sans_categorie');
      for (final k in ['id', 'code', 'produitId']) {
        if (p[k] != null) categorieDe['${p[k]}'] = cat;
      }
      final seuil = p['seuilAlerte'];
      final stock = p['stock'] is num ? p['stock'] as num : (p['stockGros'] is num || p['stockDetail'] is num ? _montant(p['stockGros']) + _montant(p['stockDetail']) : null);
      if (seuil is num && seuil > 0 && stock != null && stock <= seuil) sous[cat] = (sous[cat] ?? 0) + 1;
    }
    for (final l in lots ?? const <Map<String, Object?>>[]) {
      if (_montant(l['quantiteRestante']) <= 0) continue;
      final d = _dateDe(l['datePeremption']);
      if (d == null) continue;
      final cat = categorieDe['${l['produitId']}'] ?? 'sans_categorie';
      if (d.compareTo(auj) < 0) {
        perimes[cat] = (perimes[cat] ?? 0) + 1;
      } else if (d.compareTo(limitePeremption) <= 0) {
        proches[cat] = (proches[cat] ?? 0) + 1;
      }
    }
    int? vu(int? n) => n != null && n >= ventSeuilPetitEffectif ? n : null;
    final codes = {...sous.keys, ...proches.keys, ...perimes.keys}.toList()..sort();
    final lignes = <Map<String, Object?>>[];
    final reste = [0, 0, 0];
    for (final code in codes) {
      final s = sous[code] ?? 0, p = proches[code] ?? 0, x = perimes[code] ?? 0;
      // Une catégorie dont AUCUN compte n'atteint le seuil rejoint « autres » ; sinon chaque compte sous le seuil est masqué.
      if (s < ventSeuilPetitEffectif && p < ventSeuilPetitEffectif && x < ventSeuilPetitEffectif) {
        reste[0] += s;
        reste[1] += p;
        reste[2] += x;
        continue;
      }
      lignes.add({'code': code, 'sous_seuil': vu(s), 'proches_peremption': vu(p), 'perimes': vu(x)});
    }
    if (reste.any((n) => n > 0)) lignes.add({'code': ventCodeAutres, 'sous_seuil': vu(reste[0]), 'proches_peremption': vu(reste[1]), 'perimes': vu(reste[2])});
    return lignes.take(ventMaxLignes).toList();
  }

  return {
    'seuil': ventSeuilPetitEffectif,
    'recettes': {'j7': recettes(j7), 'j30': recettes(j30)},
    'frequentation': {'j7': frequentation(j7), 'j30': frequentation(j30)},
    'creances': creances(),
    'stocks_critiques': stocks(),
  };
}

// ---------------------------------------------------------------------------------------------------------------------------------------------
// Le schéma fermé, contrôlé à la mère avant l'envoi et au téléphone à la réception.
// ---------------------------------------------------------------------------------------------------------------------------------------------

/// Vérifie STRICTEMENT les ventilations : champs permis seuls, codes de forme imposée, plafonds, et la RÈGLE DE CLOISONNEMENT : tout nombre présent atteint le seuil (jamais un effectif
/// inférieur à [ventSeuilPetitEffectif]), tout montant a un nombre de pièces visible. Liste vide : conforme.
List<String> ventValider(Object? v) {
  final d = <String>[];
  if (v is! Map) return ['ventilations : objet attendu'];
  const permis = {'seuil', 'recettes', 'frequentation', 'creances', 'stocks_critiques'};
  for (final k in v.keys) {
    if (!permis.contains(k)) d.add('ventilations.$k : champ inattendu');
  }
  for (final k in permis) {
    if (!v.containsKey(k)) d.add('ventilations.$k : champ manquant');
  }
  if (v['seuil'] is! int || (v['seuil'] as int) < ventSeuilPetitEffectif) d.add('ventilations.seuil : seuil entier d’au moins $ventSeuilPetitEffectif attendu');
  final seuil = v['seuil'] is int && (v['seuil'] as int) >= ventSeuilPetitEffectif ? v['seuil'] as int : ventSeuilPetitEffectif;

  void mesure(Object? x, String chemin) {
    if (x == null) return;
    if (x is! int || x < seuil) d.add('$chemin : $ventRegleCloisonnement, un effectif inférieur à $seuil ne se publie pas');
  }

  void montant(Object? x, String chemin) {
    if (x == null) return;
    if (x is! int || x < 0 || x > 10000000000000) d.add('$chemin : montant entier positif attendu');
  }

  void liste(Object? l, String chemin, Set<String> cles, {required bool avecMontant}) {
    if (l == null) return;
    if (l is! List) {
      d.add('$chemin : liste attendue');
      return;
    }
    if (l.length > ventMaxLignes) d.add('$chemin : plus de $ventMaxLignes lignes');
    for (var i = 0; i < l.length && i < ventMaxLignes; i++) {
      final x = l[i];
      final c = '$chemin[$i]';
      if (x is! Map) {
        d.add('$c : objet attendu');
        continue;
      }
      for (final k in x.keys) {
        if (!cles.contains(k)) d.add('$c.$k : champ inattendu');
      }
      for (final k in cles) {
        if (!x.containsKey(k)) d.add('$c.$k : champ manquant');
      }
      final code = x['code'];
      if (code is! String || !_reCodeVent.hasMatch(code)) d.add('$c.code : code de forme imposée attendu');
      for (final k in cles.where((k) => k != 'code' && k != 'montant')) {
        mesure(x[k], '$c.$k');
      }
      if (avecMontant) {
        montant(x['montant'], '$c.montant');
        if (x['montant'] != null && x['nb'] == null) d.add('$c.montant : $ventRegleCloisonnement, un montant sans effectif visible ne se publie pas');
      }
    }
  }

  final r = v['recettes'];
  if (r is! Map) {
    d.add('ventilations.recettes : objet attendu');
  } else {
    for (final p in ['j7', 'j30']) {
      final x = r[p];
      if (x == null) continue;
      if (x is! Map) {
        d.add('ventilations.recettes.$p : objet attendu');
        continue;
      }
      for (final k in x.keys) {
        if (k != 'modes' && k != 'categories') d.add('ventilations.recettes.$p.$k : champ inattendu');
      }
      liste(x['modes'], 'ventilations.recettes.$p.modes', {'code', 'nb', 'montant'}, avecMontant: true);
      liste(x['categories'], 'ventilations.recettes.$p.categories', {'code', 'nb', 'montant'}, avecMontant: true);
    }
    for (final k in r.keys) {
      if (k != 'j7' && k != 'j30') d.add('ventilations.recettes.$k : champ inattendu');
    }
  }
  final f = v['frequentation'];
  if (f is! Map) {
    d.add('ventilations.frequentation : objet attendu');
  } else {
    for (final k in f.keys) {
      if (k != 'j7' && k != 'j30') d.add('ventilations.frequentation.$k : champ inattendu');
    }
    for (final p in ['j7', 'j30']) {
      liste(f[p], 'ventilations.frequentation.$p', {'code', 'nb'}, avecMontant: false);
    }
  }
  liste(v['creances'], 'ventilations.creances', {'code', 'nb', 'montant'}, avecMontant: true);
  if (v['creances'] is List) {
    for (final x in (v['creances'] as List)) {
      if (x is Map && !ventTranches.contains(x['code'])) d.add('ventilations.creances : tranche inconnue');
    }
  }
  liste(v['stocks_critiques'], 'ventilations.stocks_critiques', {'code', 'sous_seuil', 'proches_peremption', 'perimes'}, avecMontant: false);
  return d;
}
