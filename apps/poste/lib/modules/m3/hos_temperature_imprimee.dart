import 'package:sigh_domaine/sigh_domaine.dart';

import '../../donnees/magasin.dart';
import '../../impression/piece.dart';

/// LA FEUILLE DE TEMPÉRATURE IMPRIMÉE (Direction, 29/11/2026 : « importation d'une fiche de température patient hospitalisé ») : le formulaire papier de la clinique. Un cartouche d'identité (nom, prénoms,
/// âge, sexe, poids, taille, IMC, service, numéro de dossier, chambre, lit, médecin traitant, année, mois), puis une grille de sept jours (matin, midi, soir) avec cinq échelles à gauche (TA, pouls, T, FR,
/// diurèse), des lignes libres et le nom de l'infirmier. Les relevés de constantes du patient s'y reportent : T en points reliés, pouls en croix, TA en barre (systolique à diastolique), FR en carré, diurèse
/// en cercle. Une feuille tient sept jours ; un séjour plus long donne une feuille de plus. Le dessin est vectoriel (aperçu et PDF identiques).

const List<String> _mois = ['janvier', 'février', 'mars', 'avril', 'mai', 'juin', 'juillet', 'août', 'septembre', 'octobre', 'novembre', 'décembre'];

PartForm _x(String t, {bool gras = false}) => TxtForm(t, gras: gras);
PartForm _p(Object? v, [double mm = 30]) => PointsForm(v == null || '$v'.trim().isEmpty ? '' : '$v'.trim(), largeurMm: mm);

CelluleForm _champ(String libelle, Object? valeur, {int flex = 1, double mm = 30}) => CelluleForm([
      [_x('$libelle : ', gras: true), _p(valeur, mm)]
    ], flex: flex);

String _jj(DateTime d) => '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}';

num? _num(Object? v) => v is num ? v : num.tryParse('${v ?? ''}'.replaceAll(',', '.'));

/// Les blocs de la feuille (une feuille de sept jours après l'autre, séparées par un saut de page).
List<BlocPiece> blocsFeuilleTemperature({required Fiche admission, Fiche? patient, required List<Fiche> releves, required DateTime auj}) {
  final feuilles = ftFeuilles(releves, auj: auj);
  final nom = '${patient?['nom'] ?? admission['patient'] ?? ''}'.trim();
  final prenoms = '${patient?['prenom'] ?? ''}'.trim();
  final naissance = DateTime.tryParse('${patient?['dateNaissance'] ?? ''}');
  final age = naissance == null ? null : '${(auj.difference(naissance).inDays / 365.25).floor()} ans';
  final sexe = '${patient?['sexe'] ?? ''}'.trim();
  // Le dernier poids et la dernière taille relevés (du plus récent au plus ancien).
  final recents = [...releves]..sort((a, b) => ('${b['date']} ${b['heure']}').compareTo('${a['date']} ${a['heure']}'));
  num? dernier(String cle) {
    for (final r in recents) {
      final v = _num(r[cle]);
      if (v != null) return v;
    }
    return null;
  }

  final poids = dernier('poids'), taille = dernier('taille');
  final imc = ftImc(poids, taille);
  final chambre = '${admission['chambre'] ?? ''}'.trim();

  final blocs = <BlocPiece>[];
  for (var i = 0; i < feuilles.length; i++) {
    final f = feuilles[i];
    final dernierJour = f.premierJour.add(const Duration(days: ftJoursParFeuille - 1));
    final moisTexte = f.premierJour.month == dernierJour.month ? _mois[f.premierJour.month - 1] : '${_mois[f.premierJour.month - 1]} / ${_mois[dernierJour.month - 1]}';
    final annee = f.premierJour.year == dernierJour.year ? '${f.premierJour.year}' : '${f.premierJour.year} / ${dernierJour.year}';
    blocs.add(BlocFormulaire([
      // SERVICE et MÉDECIN TRAITANT (10/12/2026) : lus du séjour quand il les porte ; sinon la ligne reste à remplir à la main (rien d'inventé).
      RangeeForm([_champ('NOM', nom, flex: 6, mm: 60), _champ('SERVICE', admission['service'], flex: 4, mm: 36), _champ('ANNÉE', annee, flex: 3, mm: 24)]),
      RangeeForm([_champ('PRÉNOMS', prenoms, flex: 6, mm: 60), _champ('N° DOSSIER', admission['patientCode'], flex: 4, mm: 36), _champ('MOIS', moisTexte, flex: 3, mm: 24)]),
      RangeeForm([_champ('ÂGE', age, flex: 3, mm: 22), _champ('SEXE', sexe, flex: 3, mm: 22), _champ('CHAMBRE', chambre, flex: 3, mm: 22), _champ('LIT', admission['lit'], flex: 3, mm: 22)]),
      RangeeForm([
        _champ('POIDS', poids == null ? null : '$poids kg', flex: 3, mm: 22),
        _champ('TAILLE', taille == null ? null : '$taille cm', flex: 3, mm: 22),
        _champ('IMC', imc, flex: 2, mm: 14),
        _champ('MÉDECIN TRAITANT', admission['medecinTraitant'] ?? admission['medecin'], flex: 5, mm: 40),
      ]),
    ], serre: true));
    blocs.add(BlocDessin(_l, _hauteur, _grille(f)));
    blocs.add(const BlocTexte('Légende : T ● (points reliés) · POULS × · TA | (de la systolique à la diastolique, en cmHg) · FR ■ · DIURÈSE ○ (en mL). M = matin (avant 11 h), Mi = midi (11 h à 16 h 59), S = soir (17 h et après).', italique: true));
    if (i < feuilles.length - 1) blocs.add(const SautDePage());
  }
  return blocs;
}

// ---------------------------------------------------------------------------------------------------------------------------------------------
// La grille (millimètres)
// ---------------------------------------------------------------------------------------------------------------------------------------------
/// Largeur de la grille : celle du corps de la page A4 (210 mm moins deux marges de 12 mm), au millimètre près.
const double _l = 184;
const List<double> _largeursEchelles = [11, 14, 10, 10, 14];
const List<FtEchelle> _echelles = [ftEchelleTa, ftEchellePouls, ftEchelleTemperature, ftEchelleFr, ftEchelleDiurese];
const double _hDate = 7, _hLibelles = 6, _hBande = 15, _hLigne = 6, _hPied = 8;
const int _lignesLibres = 9;
const double _haut = _hDate + _hLibelles; // haut de la première bande
const double _basBandes = _haut + 6 * _hBande;
const double _basLignes = _basBandes + _lignesLibres * _hLigne;
const double _hauteur = _basLignes + _hPied;

double get _xJours => _largeursEchelles.fold(0.0, (a, b) => a + b);
double get _lCol => (_l - _xJours) / (ftJoursParFeuille * ftCreneaux.length);

List<PrimDessin> _grille(FtFeuille f) {
  final p = <PrimDessin>[];
  final x0 = _xJours;
  final col = _lCol;
  // Cadre, traits de la grille.
  p.add(const RectD(0, _hDate, _l, _hauteur - _hDate, epaisseur: 0.35));
  // Une feuille sans relevé est une feuille VIERGE : ses dates restent à écrire à la main.
  p.add(RectD(x0, 0, _l - x0, _hDate, epaisseur: 0.35));
  p.add(RectD(x0 - 14, 0, 14, _hDate, epaisseur: 0.35));
  p.add(TexteD(x0 - 7, 1.6, 'DATE', taille: 6, gras: true, centre: true));
  p.add(const TraitD(0, _haut, _l, _haut, epaisseur: 0.35));
  // Colonnes des échelles.
  var x = 0.0;
  for (var i = 0; i < _echelles.length; i++) {
    final e = _echelles[i];
    final w = _largeursEchelles[i];
    if (i > 0) p.add(TraitD(x, _hDate, x, _basBandes, epaisseur: 0.3));
    p.add(TexteD(x + w / 2, _hDate + 1.4, e.nom, taille: 5.5, gras: true, centre: true));
    // Les graduations à gauche de chaque bande.
    for (var b = 0; b < 6; b++) {
      p.add(TexteD(x + w / 2, _haut + b * _hBande + 1.2, e.graduations[b].$1, taille: 5.5, centre: true));
    }
    x += w;
  }
  p.add(TraitD(x0, _hDate, x0, _hauteur, epaisseur: 0.35));
  // Les sept jours : trois colonnes (M, Mi, S) sous une cellule de date.
  for (var d = 0; d < ftJoursParFeuille; d++) {
    final xd = x0 + d * ftCreneaux.length * col;
    final jour = f.premierJour.add(Duration(days: d));
    if (d > 0) p.add(TraitD(xd, 0, xd, _hauteur, epaisseur: 0.35));
    p.add(TexteD(xd + 1.5 * col, 1.6, f.releves.isEmpty ? '' : _jj(jour), taille: 5.5, centre: true));
    for (var s = 0; s < 3; s++) {
      final xs = xd + s * col;
      if (s > 0) p.add(TraitD(xs, _hDate, xs, _basLignes, epaisseur: 0.12));
      p.add(TexteD(xs + col / 2, _hDate + 1.4, ftCreneaux[s], taille: 5.2, gras: true, centre: true));
    }
  }
  // Les bandes : un trait fort à chaque graduation, quatre traits fins entre deux (cinq lignes par bande, comme le papier).
  for (var b = 0; b <= 6; b++) {
    final y = _haut + b * _hBande;
    p.add(TraitD(0, y, _l, y, epaisseur: 0.3));
    if (b < 6) {
      for (var k = 1; k < 5; k++) {
        p.add(TraitD(x0, y + k * _hBande / 5, _l, y + k * _hBande / 5, epaisseur: 0.1, gris: 0.45));
      }
    }
  }
  // Les lignes libres, puis le pied : le nom de l'infirmier.
  for (var k = 1; k <= _lignesLibres; k++) {
    p.add(TraitD(0, _basBandes + k * _hLigne, _l, _basBandes + k * _hLigne, epaisseur: 0.15));
  }
  p.add(const TexteD(1.5, _basLignes + 2.3, 'NOM DE L’INFIRMIÈRE/ER', taille: 5.5, gras: true));
  // LE NOM DE L'INFIRMIER(ÈRE) DU JOUR (10/12/2026) : l'agent qui a saisi les relevés de ce jour (nom de famille, plusieurs séparés par « / »), dans la case du jour ; vide sans relevé.
  for (var d = 0; d < ftJoursParFeuille; d++) {
    final noms = <String>[];
    for (final r in f.releves) {
      if (ftRangDuJour(f, r) != d) continue;
      final n = '${r['saisiPar'] ?? ''}'.trim().split(RegExp(r'\s+')).first;
      if (n.isNotEmpty && !noms.contains(n)) noms.add(n);
    }
    if (noms.isEmpty) continue;
    final t = noms.join(' / ');
    p.add(TexteD(x0 + (d + 0.5) * ftCreneaux.length * col, _basLignes + 2.3, t.length > 20 ? '${t.substring(0, 19)}…' : t, taille: 5, centre: true));
  }

  // Le report des relevés.
  double y(FtEchelle e, num v) => _haut + ftPosition(e, v) * _hBande;
  final pointsT = <(double, double)>[];
  for (final r in f.releves) {
    final rang = ftRangDuJour(f, r);
    if (rang == null) continue;
    final cx = x0 + (rang * ftCreneaux.length + ftCreneau(r['heure']) + 0.5) * col;
    final t = _num(r['temperature']);
    if (t != null) pointsT.add((cx, y(ftEchelleTemperature, t)));
    final fc = _num(r['fc']);
    if (fc != null) p.add(CroixD(cx, y(ftEchellePouls, fc), 1.4, epaisseur: 0.3));
    final sys = _num(r['tensionSys']), dia = _num(r['tensionDia']);
    if (sys != null) {
      final ys = y(ftEchelleTa, sys);
      final yd = dia == null ? ys : y(ftEchelleTa, dia);
      p.add(TraitD(cx, ys, cx, yd, epaisseur: 0.5));
      p.add(TraitD(cx - 0.9, ys, cx + 0.9, ys, epaisseur: 0.4));
      if (dia != null) p.add(TraitD(cx - 0.9, yd, cx + 0.9, yd, epaisseur: 0.4));
    }
    final fr = _num(r['fr']);
    if (fr != null) {
      final yf = y(ftEchelleFr, fr);
      p.add(RectD(cx - 0.8, yf - 0.8, 1.6, 1.6, epaisseur: 0.2, remplissage: 0));
    }
    final di = _num(r['diurese']);
    if (di != null) p.add(CercleD(cx, y(ftEchelleDiurese, di), 0.9, epaisseur: 0.3));
  }
  for (var i = 1; i < pointsT.length; i++) {
    p.add(TraitD(pointsT[i - 1].$1, pointsT[i - 1].$2, pointsT[i].$1, pointsT[i].$2, epaisseur: 0.3));
  }
  for (final (cx, cy) in pointsT) {
    p.add(CercleD(cx, cy, 0.9, plein: true, epaisseur: 0.3));
  }
  return p;
}

