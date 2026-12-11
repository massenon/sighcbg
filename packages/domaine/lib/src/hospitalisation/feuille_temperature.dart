/// LA FEUILLE DE TEMPÉRATURE PAPIER (Direction, 29/11/2026 : « importation d'une fiche de température patient hospitalisé »). Le formulaire de la clinique : un cartouche d'identité (nom, prénoms, âge, sexe,
/// poids, taille, IMC, service, numéro de dossier, chambre, lit, médecin traitant, année, mois) et une grille de SEPT jours, chacun en trois colonnes (M = matin, Mi = midi, S = soir) ; à gauche cinq échelles
/// (TA, pouls, T, FR, diurèse) de six graduations. Les relevés de constantes du patient s'y reportent.
///
/// Règles pures, sans écran : le créneau d'un relevé, les feuilles de sept jours, la place d'une valeur sur une échelle.

/// Le nombre de jours d'une feuille.
const int ftJoursParFeuille = 7;

/// Les trois colonnes d'un jour : matin, midi, soir.
const List<String> ftCreneaux = ['M', 'Mi', 'S'];

/// Le créneau d'un relevé d'après son heure « HH:mm » : 0 matin (avant 11 h), 1 midi (de 11 h à 16 h 59), 2 soir (17 h et après). Une heure illisible tombe au matin.
int ftCreneau(Object? heure) {
  final m = RegExp(r'^(\d{1,2})').firstMatch('${heure ?? ''}'.trim());
  final h = m == null ? 0 : int.parse(m.group(1)!);
  return h < 11 ? 0 : (h < 17 ? 1 : 2);
}

/// Une échelle de la feuille : le nom de la grandeur, l'unité et ses SIX graduations, de la plus haute à la plus basse, avec la valeur de chacune dans l'unité de saisie.
class FtEchelle {
  const FtEchelle(this.nom, this.unite, this.graduations);
  final String nom;
  final String unite;

  /// (libellé imprimé, valeur) de la graduation la plus haute à la plus basse.
  final List<(String, num)> graduations;
}

/// TA en cmHg (la saisie du poste, `12/8`), pouls en battements par minute, température en °C, fréquence respiratoire par minute, diurèse en mL (imprimée en litres).
const FtEchelle ftEchelleTa = FtEchelle('TA', 'cmHg', [('30', 30), ('25', 25), ('20', 20), ('15', 15), ('10', 10), ('5', 5)]);
const FtEchelle ftEchellePouls = FtEchelle('POULS', 'bpm', [('180', 180), ('140', 140), ('120', 120), ('100', 100), ('80', 80), ('60', 60)]);
const FtEchelle ftEchelleTemperature = FtEchelle('T', '°C', [('41', 41), ('40', 40), ('39', 39), ('38', 38), ('37', 37), ('36', 36)]);
const FtEchelle ftEchelleFr = FtEchelle('FR', '/min', [('60', 60), ('50', 50), ('40', 40), ('30', 30), ('20', 20), ('10', 10)]);
const FtEchelle ftEchelleDiurese = FtEchelle('DIUR', 'mL', [('2,5 L', 2500), ('2 L', 2000), ('1,5 L', 1500), ('1 L', 1000), ('0,5 L', 500), ('0', 0)]);

/// La place d'une [valeur] sur l'échelle, en BANDES depuis la première graduation : 0 est la graduation la plus haute, 5 la plus basse, 6 le bas de la grille. Interpolation linéaire entre deux graduations (les
/// graduations du pouls ne sont pas à pas égal) ; au-delà des extrémités la place est bornée à la grille (0 à 6).
double ftPosition(FtEchelle e, num valeur) {
  final g = e.graduations;
  if (valeur >= g.first.$2) return 0;
  for (var i = 0; i < g.length - 1; i++) {
    final haut = g[i].$2, bas = g[i + 1].$2;
    if (valeur <= haut && valeur >= bas) return i + (haut - valeur) / (haut - bas);
  }
  // Sous la dernière graduation : la dernière bande, au pas de la précédente, jusqu'au bas de la grille.
  final pas = g[g.length - 2].$2 - g.last.$2;
  final sous = (g.last.$2 - valeur) / pas;
  return (g.length - 1 + sous).clamp(g.length - 1, g.length).toDouble();
}

/// Les feuilles d'un séjour : les relevés rangés du plus ancien au plus récent, coupés en blocs de [ftJoursParFeuille] jours calendaires à partir de la date du premier relevé. Sans relevé, une feuille
/// vide (la feuille se remplit à la main). Chaque feuille porte la date de son premier jour et ses relevés.
typedef FtFeuille = ({DateTime premierJour, List<Map<String, Object?>> releves});

List<FtFeuille> ftFeuilles(List<Map<String, Object?>> releves, {required DateTime auj}) {
  DateTime? jour(Map<String, Object?> r) => DateTime.tryParse('${r['date'] ?? ''}');
  final valides = [for (final r in releves) if (jour(r) != null) r]..sort((a, b) => ('${a['date']} ${a['heure'] ?? ''}').compareTo('${b['date']} ${b['heure'] ?? ''}'));
  if (valides.isEmpty) return [(premierJour: DateTime(auj.year, auj.month, auj.day), releves: <Map<String, Object?>>[])];
  final feuilles = <FtFeuille>[];
  var debut = _jour(jour(valides.first)!);
  var courants = <Map<String, Object?>>[];
  for (final r in valides) {
    final j = _jour(jour(r)!);
    if (j.difference(debut).inDays >= ftJoursParFeuille) {
      feuilles.add((premierJour: debut, releves: courants));
      debut = j;
      courants = [];
    }
    courants.add(r);
  }
  feuilles.add((premierJour: debut, releves: courants));
  return feuilles;
}

DateTime _jour(DateTime d) => DateTime(d.year, d.month, d.day);

/// Le rang du jour d'un relevé dans sa feuille (0 à 6), ou `null` s'il n'y tient pas.
int? ftRangDuJour(FtFeuille f, Map<String, Object?> releve) {
  final d = DateTime.tryParse('${releve['date'] ?? ''}');
  if (d == null) return null;
  final rang = _jour(d).difference(f.premierJour).inDays;
  return rang >= 0 && rang < ftJoursParFeuille ? rang : null;
}

/// L'IMC (kg/m²) à une décimale d'après le poids (kg) et la taille (cm) ; `null` si l'un manque ou est nul.
double? ftImc(num? poids, num? tailleCm) {
  if (poids == null || tailleCm == null || poids <= 0 || tailleCm <= 0) return null;
  final m = tailleCm / 100;
  return (poids / (m * m) * 10).round() / 10;
}
