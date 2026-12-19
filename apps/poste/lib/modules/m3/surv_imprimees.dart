import 'package:sigh_domaine/sigh_domaine.dart';

import '../../donnees/magasin.dart';
import '../../impression/piece.dart';

/// LES FICHES DE SOINS IMPRIMÉES (Direction, 10/12/2026 : « impressions de soins » d'après les formulaires papier reçus ce jour, sans aucune identité écrite) :
///  * la FICHE DE SURVEILLANCE : nom, prénoms, puis le tableau « dates / heures / température / TA / FR / pouls / diurèse », rempli avec les relevés du patient (accueil et lit réunis,
///    `hosRelevesDe`), complété de lignes vierges pour la suite à la main ;
///  * la FICHE DE SURVEILLANCE TRANSFUSIONNELLE : structure, service, date, nom, prénoms, âge et sexe, référence de la poche de PSL, heure du début de la transfusion, puis la grille
///    « éléments de surveillance × horaires » (avant la pose, 15 min, toutes les 30 minutes, fin, 1 h et 2 h après, observations), la conclusion et la personne responsable de la
///    surveillance (son nom sous la ligne de signature). Remplie avec une surveillance enregistrée ; VIERGE et pré-identifiée sinon.
/// Le moteur est celui des pièces A4 (`PieceA4` : en-tête de l'identité de la clinique, aperçu, impression et « Enregistrer sous » sur Téléchargements). L'identité vient des paramètres
/// de la clinique, jamais d'une valeur écrite ici.

PartForm _x(String t, {bool gras = false}) => TxtForm(t, gras: gras);
PartForm _p(Object? v, [double mm = 30]) => PointsForm(v == null || '$v'.trim().isEmpty ? '' : '$v'.trim(), largeurMm: mm);

CelluleForm _champ(String libelle, Object? valeur, {int flex = 1, double mm = 30}) => CelluleForm([
      [_x('$libelle : ', gras: true), _p(valeur, mm)]
    ], flex: flex);

String _jour(Object? v) {
  final d = DateTime.tryParse('${v ?? ''}'.length >= 10 ? '$v'.substring(0, 10) : '${v ?? ''}');
  return d == null ? '' : dateFR(d);
}

/// L'âge en années révolues à [auj], de la date de naissance ; sinon l'âge déclaré ; sinon vide (rien d'inventé).
String _age(Fiche? patient, DateTime auj) {
  final n = DateTime.tryParse('${patient?['dateNaissance'] ?? ''}');
  if (n != null && !n.isAfter(auj)) {
    var a = auj.year - n.year;
    if (auj.month < n.month || (auj.month == n.month && auj.day < n.day)) a--;
    return '$a ans';
  }
  final d = '${patient?['age'] ?? ''}'.trim();
  return d.isEmpty ? '' : '$d ans';
}

String _n(Object? v) => v is num ? hosNum(v) : ('${v ?? ''}'.trim());

// ---------------------------------------------------------------------------------------------------------------------------------------------
// La fiche de surveillance
// ---------------------------------------------------------------------------------------------------------------------------------------------

/// Le nombre de lignes au moins du tableau (le papier en porte une vingtaine) : les relevés, puis des lignes vierges.
const int fsLignesMin = 22;

/// Les blocs de la FICHE DE SURVEILLANCE de [patient] : [releves] sont ceux de `hosRelevesDe` (date, heure, température, tension, pouls, FR, diurèse), dans n'importe quel ordre.
List<BlocPiece> blocsFicheSurveillance({required Fiche patient, required List<Fiche> releves, int lignesMin = fsLignesMin}) {
  final tries = [...releves]..sort((a, b) => ('${a['date']} ${a['heure']}').compareTo('${b['date']} ${b['heure']}'));
  final lignes = <Fiche>[];
  String? precedente;
  for (final r in tries) {
    final d = '${r['date'] ?? ''}';
    lignes.add({
      // La date n'est écrite qu'à la première ligne du jour, comme on remplit le papier.
      'date': d == precedente ? '' : _jour(d),
      'heure': '${r['heure'] ?? ''}',
      'temperature': r['temperature'] == null ? '' : '${_n(r['temperature']).replaceAll('.', ',')} °C',
      'ta': hosTensionAffichee(r) ?? '',
      'fr': _n(r['fr']),
      'pouls': _n(r['pouls'] ?? r['fc']),
      'diurese': r['diurese'] == null || '${r['diurese']}'.trim().isEmpty ? '' : hosDiureseTexte(r['diurese']),
    });
    precedente = d;
  }
  while (lignes.length < lignesMin) {
    // Une espace insécable : la ligne vierge garde la hauteur d'une ligne écrite (une cellule vide s'écrase au rendu).
    lignes.add(const {'date': ' ', 'heure': '', 'temperature': '', 'ta': '', 'fr': '', 'pouls': '', 'diurese': ''});
  }
  return [
    BlocFormulaire([
      RangeeForm([_champ('NOM', patient['nom'], flex: 6, mm: 60), _champ('PRÉNOMS', patient['prenom'], flex: 6, mm: 60)]),
    ], serre: true),
    BlocTableau(TableauEtat(colonnes: [
      ColonneEtat(libelle: 'DATES', valeur: (r) => r['date']),
      ColonneEtat(libelle: 'HEURES', valeur: (r) => r['heure']),
      ColonneEtat(libelle: 'TEMPÉRATURE', droite: true, valeur: (r) => r['temperature']),
      ColonneEtat(libelle: 'TA (cmHg)', droite: true, valeur: (r) => r['ta']),
      ColonneEtat(libelle: 'FR', droite: true, valeur: (r) => r['fr']),
      ColonneEtat(libelle: 'POULS', droite: true, valeur: (r) => r['pouls']),
      ColonneEtat(libelle: 'DIURÈSE', droite: true, valeur: (r) => r['diurese']),
    ], lignes: lignes)),
    if (tries.isEmpty) const BlocTexte('Aucun relevé enregistré pour ce patient : fiche à remplir à la main.', italique: true),
  ];
}

// ---------------------------------------------------------------------------------------------------------------------------------------------
// La fiche de surveillance transfusionnelle
// ---------------------------------------------------------------------------------------------------------------------------------------------

/// Les colonnes horaires du papier, rattachées aux temps du protocole (`hosTempsTransfusion`) : « toutes les 30 minutes » compte quatre colonnes (30, 60, 90 et 120 min) ; le
/// protocole du logiciel relève 30, 60 et 90 min, la quatrième reste à remplir à la main.
const List<(String?, String)> ftrColonnes = [
  ('t0', 'Avant la pose'),
  ('t15', '15 min'),
  ('t30', '30 min'),
  ('t60', '60 min'),
  ('t90', '90 min'),
  (null, '120 min'),
  ('fin', 'Fin'),
  ('h1', '1 h après'),
  ('h2', '2 h après'),
];

/// Les blocs de la FICHE DE SURVEILLANCE TRANSFUSIONNELLE. [fiche] : une surveillance enregistrée (`surveillancesTransfusion`) ; `null` : fiche VIERGE, pré-identifiée par
/// [patient] s'il est donné. [structure] : le nom de la clinique, lu de son identité par l'appelant.
List<BlocPiece> blocsFicheTransfusion({Fiche? fiche, Fiche? patient, required String structure, required DateTime auj, String? service}) {
  final valeurs = (fiche?['valeurs'] as Map?)?.cast<String, Object?>() ?? const <String, Object?>{};
  String cel(String? temps, String element) {
    if (temps == null) return '';
    final x = (valeurs[temps] as Map?)?[element];
    return x == null ? '' : '$x'.trim();
  }

  final nom = '${patient?['nom'] ?? ''}'.trim();
  final prenoms = '${patient?['prenom'] ?? ''}'.trim();
  final nomAffiche = nom.isEmpty && fiche != null ? '${fiche['patient'] ?? ''}' : nom;
  final sexe = '${patient?['sexe'] ?? ''}'.trim();
  final age = patient == null ? '' : _age(patient, fiche == null ? auj : (DateTime.tryParse('${fiche['date'] ?? ''}') ?? auj));
  final ageSexe = [if (age.isNotEmpty) age, if (sexe.isNotEmpty) sexe].join(' / ');
  final produit = fiche == null ? null : [for (final p in hosProduitsSanguins) if (p.code == fiche['produit']) p.libelle].firstOrNull;
  String groupe(Object? abo, Object? rh) => '${abo ?? ''}'.trim().isEmpty ? '' : '$abo ${rh == 'neg' ? 'Rh−' : 'Rh+'}';
  final groupes = fiche == null ? '' : [groupe(fiche['aboPatient'], fiche['rhPatient']), groupe(fiche['aboPoche'], fiche['rhPoche'])].where((x) => x.isNotEmpty).join(' → ');
  final lignes = [
    for (final e in hosElementsTransfusion)
      {
        'element': e.$3.isEmpty ? e.$2 : '${e.$2} (${e.$3})',
        for (final (t, _) in ftrColonnes) t ?? '120': cel(t, e.$1),
        'obs': '',
      }
  ];
  return [
    BlocFormulaire([
      RangeeForm([_champ('STRUCTURE', structure, flex: 6, mm: 80), _champ('SERVICE', fiche?['service'] ?? service, flex: 4, mm: 50)]),
      RangeeForm([
        _champ('Date', fiche == null ? '' : _jour(fiche['date']), flex: 3, mm: 28),
        _champ('Nom', nomAffiche, flex: 4, mm: 40),
        _champ('Prénoms', prenoms, flex: 4, mm: 40),
        _champ('Âge / Sexe', ageSexe, flex: 3, mm: 26),
      ]),
      RangeeForm([_champ('Référence de la poche de PSL', fiche?['pochePSL'], flex: 7, mm: 70), _champ('Heure du début de la TS', fiche?['debut'], flex: 4, mm: 30)]),
      RangeeForm([
        _champ('Produit sanguin', produit, flex: 5, mm: 45),
        _champ('Groupes (patient → poche)', groupes, flex: 5, mm: 40),
        _champ('Contrôle ultime au lit', fiche == null || fiche['produit'] == null ? null : (fiche['controleUltime'] == true ? 'validé' : 'non validé'), flex: 4, mm: 22),
      ]),
    ], serre: true),
    BlocTableau(TableauEtat(colonnes: [
      ColonneEtat(libelle: 'Éléments de surveillance', valeur: (r) => r['element']),
      for (final (t, l) in ftrColonnes) ColonneEtat(libelle: l, valeur: (r) => r[t ?? '120']),
      ColonneEtat(libelle: 'Observations', valeur: (r) => r['obs']),
    ], lignes: lignes)),
    BlocFormulaire([
      RangeeForm([
        _champ('Réaction / incident',
            fiche == null ? null : (fiche['incident'] == true ? 'OUI — ${'${fiche['natureIncident'] ?? ''}'.trim().isEmpty ? 'non précisé' : fiche['natureIncident']}' : 'Non'),
            flex: 1, mm: 140),
      ]),
      RangeeForm([_champ('Conclusion', fiche?['conclusion'], flex: 1, mm: 160)]),
    ], serre: true),
    if (fiche == null) const BlocTexte('Fiche vierge : aucune surveillance n’est enregistrée pour ce patient à cette date ; elle se remplit à la main au lit du patient.', italique: true),
  ];
}

/// La signature de la fiche transfusionnelle : la personne responsable de la surveillance, son nom SOUS la ligne (règle du 06/12/2026) ; vide sur une fiche vierge.
Signature signatureTransfusion(Fiche? fiche) => Signature('Personne responsable de la surveillance', nom: '${fiche?['responsable'] ?? ''}'.trim().isEmpty || fiche?['responsable'] == '—' ? null : '${fiche!['responsable']}', nomFige: true);

/// Le patient d'une surveillance transfusionnelle (par identifiant, sinon par code dossier).
Fiche? patientDeTransfusion(Magasin m, Fiche fiche) =>
    m.collection('patients').parId(fiche['patientId']) ?? m.collection('patients').actives.where((p) => p['code'] == fiche['patientCode']).firstOrNull;
