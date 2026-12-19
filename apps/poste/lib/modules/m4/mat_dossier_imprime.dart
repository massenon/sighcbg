import 'package:sigh_domaine/sigh_domaine.dart';

import '../../donnees/magasin.dart';
import '../../impression/piece.dart';
import 'mat_commun.dart';

/// LE DOSSIER DE MATERNITÉ IMPRIMÉ AU FORMAT DU DOSSIER PAPIER (Direction, 27/11/2026 : « document complet suivi jusqu'à l'accouchement ») : cinq pages, chacune à l'image du
/// formulaire national, remplie de ce que le dossier de la parturiente porte (le reste reste à remplir à la main) :
///   1. DOSSIER OBSTÉTRICAL (identité, procréateur, antécédents, facteurs de surveillance, examens, HIV/syphilis) ;
///   2. SOINS PRÉVENTIFS ET PROMOTIONNELS et CONSULTATION PRÉNATALE (grille de visites) ;
///   3. ÉTAT DU NOUVEAU-NÉ, SOINS, DÉLIVRANCE, SENSIBILISATION, ISSUE ;
///   4. FICHE DE SURVEILLANCE INTÉGRÉE DE L'ACCOUCHÉE ET DU NOUVEAU-NÉ ;
///   5. PARTOGRAPHIE (renseignements généraux, grille tracée, légende).
/// Aucun libellé de grille n'est écrit ici que le formulaire n'écrive lui-même ; les listes (facteurs, examens, grille CPN, droits, plan) viennent des référentiels de la maternité.

PartForm _x(String t, {bool gras = false}) => TxtForm(t, gras: gras);
PartForm _p(Object? v, [double mm = 30]) => PointsForm(matVrai(v) ? '$v' : '', largeurMm: mm);
PartForm _k(String lib, bool coche, {bool apres = false}) => CaseForm(lib, cochee: coche, apres: apres);

/// Une cellule « libellé : valeur ».
CelluleForm _lv(String lib, Object? v, {double mm = 30, int flex = 1, double? taille}) => CelluleForm([
      [_x('$lib '), _p(v, mm)]
    ], flex: flex, taille: taille);

CelluleForm _titre(String t, {int flex = 1}) => CelluleForm([
      [_x(t, gras: true)]
    ], flex: flex, centre: true);

/// Oui / Non : « Oui » est coché quand la valeur est vraie, « Non » quand elle est fausse ; rien tant que le dossier n'en dit rien.
List<PartForm> _oui(Object? v) => [_k('Oui', v != null && matVrai(v)), _x(' '), _k('Non', v != null && !matVrai(v))];

String _n(Object? v) => matTexteNombre(v);

/// Les cinq pages, séparées par un saut de page.
List<BlocPiece> blocsDossierMaternite(Magasin m, Fiche d) {
  final acc = [for (final a in m.collection('accouchements').actives) if (a['dossierId'] == d['id'] || a['patientId'] == d['patientId']) a];
  final a = acc.isEmpty ? null : acc.last;
  final nais = [for (final n in m.collection('naissances').actives) if (a != null && n['accouchementId'] == a['id']) n];
  final bebe = nais.isEmpty ? null : nais.first;
  final cpn = [for (final g in m.collection('grossesses').actives) if (g['dossierId'] == d['id'] || g['patientId'] == d['patientId']) g];
  final parto = [for (final x in m.collection('partogrammes').actives) if (x['dossierId'] == d['id'] || x['patientId'] == d['patientId']) x];
  return [
    BlocFormulaire(_page1(d, a)),
    const SautDePage(),
    ..._page2(d, cpn),
    const SautDePage(),
    BlocFormulaire(_page3(a, bebe)),
    const SautDePage(),
    ..._page4(d, a),
    const SautDePage(),
    ..._page5(d, a, parto.isEmpty ? null : parto.last),
  ];
}

// ------------------------------------------------------------------------------------------------------------------------------------------
// Page 1 — DOSSIER OBSTÉTRICAL
// ------------------------------------------------------------------------------------------------------------------------------------------
List<LigneFormulaire> _page1(Fiche d, Fiche? a) {
  final facteurs = {for (final f in matFacteursCoches(d)) '${f['code']}'};
  final ex = (d['examens'] as Map?) ?? const {};
  Object? e(String k) => ex[k];
  final fs = matFacteursSurveillance;
  CelluleForm facteur(int i) => i >= fs.length
      ? const CelluleForm([[]])
      : CelluleForm([
          [_x('${fs[i]['libelle']}  '), _k('', facteurs.contains('${fs[i]['code']}')), _x(' '), _k('', false)]
        ]);
  final moitie = (fs.length / 2).ceil();
  final referee = d['referee'];
  return [
    RangeeForm([_lv('Département', null, mm: 40), _lv('Zone sanitaire', null, mm: 40)]),
    RangeeForm([_lv('Commune', IdentiteClinique.ville, mm: 30), _lv('Arrondissement', null, mm: 20), _lv('Structure sanitaire', IdentiteClinique.nomCourt, mm: 30)]),
    RangeeForm([_titre('DOSSIER OBSTÉTRICAL')]),
    RangeeForm([_lv('N° dossier', d['numeroDossier'], mm: 20), _lv('N° accouchement', a?['reference'], mm: 20), _lv('Année', matVrai(d['dateEntree']) ? '${d['dateEntree']}'.substring(0, 4) : null, mm: 10), _lv('Date d’accouchement', a != null ? matDateFR(a['dateHeure']) : null, mm: 22)]),
    RangeeForm([_lv('Date d’entrée', matVrai(d['dateEntree']) ? matDateFR(d['dateEntree']) : null, mm: 30), _lv('Date de sortie', null, mm: 30)]),
    RangeeForm([_lv('Nom et prénoms', d['patient'], mm: 45, flex: 3), _lv('Date de naissance', null, mm: 22, flex: 2), _lv('Âge', d['age'], mm: 10)]),
    RangeeForm([
      _lv('Nationalité', d['nationalite'], mm: 20),
      _lv('Profession', d['profession'], mm: 22),
      _lv('GS', null, mm: 8),
      _lv('Rh', null, mm: 8),
      _lv('Taille', matVrai(d['taille']) ? '${_n(d['taille'])} m' : null, mm: 10),
    ]),
    RangeeForm([_lv('Village / quartier de ville', d['quartier'], mm: 30, flex: 3), _lv('Carré n°', null, mm: 12), _lv('Rue n°', null, mm: 12)]),
    RangeeForm([_lv('Maison', null, mm: 20), _lv('B.P.', null, mm: 15), _lv('Tél.', d['telephone'], mm: 25)]),
    RangeeForm([_titre('PROCRÉATEUR')]),
    RangeeForm([_lv('Nom', d['procreateurNom'], mm: 35, flex: 2), _lv('Prénoms', null, mm: 25, flex: 2), _lv('Profession', d['procreateurProfession'], mm: 20), _lv('GS', d['procreateurGs'], mm: 8)]),
    RangeeForm([_lv('Rh', null, mm: 8), _lv('Électrophorèse de l’hémoglobine', null, mm: 15, flex: 2), _lv('Sérologie du conjoint', d['procreateurSerologie'], mm: 20, flex: 2), _lv('Contact', null, mm: 20)]),
    RangeeForm([_lv('Personne à contacter', d['personneContact'], mm: 35, flex: 2), _lv('Adresse', null, mm: 25, flex: 2), _lv('Tél.', d['telephoneContact'], mm: 22)]),
    RangeeForm([
      CelluleForm([
        [_x('Venue d’elle-même : '), ..._oui(referee == null ? null : !matVrai(referee))]
      ], flex: 3),
      CelluleForm([
        [_x('Référée : '), ..._oui(referee)]
      ], flex: 3),
      _lv('Si oui, par qui', d['refereePar'], mm: 30, flex: 3),
    ]),
    RangeeForm([_titre('ANTÉCÉDENTS')]),
    RangeeForm([_lv('Maladies et opérations :', d['maladies'], mm: 130)]),
    RangeeForm([_lv('Traitements en cours :', d['traitements'], mm: 130)]),
    RangeeForm([
      _lv('Allergie(s) :', d['allergies'], mm: 30, flex: 2),
      CelluleForm([
        [_x('Transfusions antérieures : '), ..._oui(d['transfusions'] == null ? null : (_n(d['transfusions']) != '0' && _n(d['transfusions']).isNotEmpty)), _x('  Nombre : '), _p(_n(d['transfusions']), 8)]
      ], flex: 3),
    ]),
    RangeeForm([_lv('Gestité', _n(d['gestite']), mm: 8), _lv('Parité', _n(d['parite']), mm: 8), _lv('Nombre d’avortements', _n(d['avortements']), mm: 8)]),
    RangeeForm([_lv('Nombre d’enfants vivants', _n(d['enfantsVivants']), mm: 8), _lv('Nombre d’enfants décédés', _n(d['enfantsDecedes']), mm: 8)]),
    RangeeForm([_lv('DDR', matVrai(d['ddr']) ? matDateFR(d['ddr']) : null, mm: 25), _lv('Date probable de l’accouchement', matVrai(d['dpa']) ? matDateFR(d['dpa']) : null, mm: 25)]),
    RangeeForm([
      for (final (t, f) in const [('Années', 1), ('Grossesses antérieures', 4), ('ÉVOLUTION', 3), ('Poids', 1), ('Sexe', 1), ('État des enfants', 3)]) CelluleForm([[_x(t, gras: true)]], flex: f, centre: true),
    ]),
    for (var i = 0; i < 5; i++)
      RangeeForm([
        for (final f in const [1, 4, 3, 1, 1, 3]) CelluleForm([[_x(' ')]], flex: f, hauteurMm: 5),
      ]),
    RangeeForm([_titre('FACTEURS DE SURVEILLANCE (Oui / Non)')]),
    for (var i = 0; i < moitie; i++) RangeeForm([facteur(i), facteur(i + moitie)]),
    RangeeForm([_titre('EXAMENS COMPLÉMENTAIRES')]),
    RangeeForm([_lv('GS', e('gs'), mm: 8), _lv('Rh', e('rh'), mm: 8), _lv('Test de Coombs indirect', e('coombs'), mm: 8, flex: 2), _lv('TPHA', e('tpha'), mm: 8), _lv('VDRL', e('vdrl'), mm: 8)]),
    RangeeForm([_lv('HIV1', e('hiv1'), mm: 8), _lv('HIV2', e('hiv2'), mm: 8), _lv('ECBU', e('ecbu'), mm: 8), _lv('Taux d’hémoglobine', e('hb'), mm: 10, flex: 2)]),
    RangeeForm([_lv('Électrophorèse de l’hémoglobine', e('electrophorese'), mm: 10, flex: 3), _lv('Toxoplasmose IgG', e('toxo_igg'), mm: 8, flex: 2), _lv('IgM', e('toxo_igm'), mm: 8), _lv('Hématocrite', e('hematocrite'), mm: 8, flex: 2), _lv('Plaquettes', e('plaquettes'), mm: 8, flex: 2)]),
    RangeeForm([_lv('Rubéole IgG', e('rubeole_igg'), mm: 8, flex: 2), _lv('IgM', e('rubeole_igm'), mm: 8), _lv('Glycémie à jeun', e('glycemie'), mm: 8, flex: 2), _lv('GP 75', e('gp75'), mm: 8), _lv('Hépatite B (à partir de 6 mois)', e('hepatiteB'), mm: 8, flex: 3)]),
    RangeeForm([_titre('HIV / SYPHILIS')]),
    RangeeForm([
      CelluleForm([
        [_x('Si HIV positif : mise sous ARV '), ..._oui(null), _x('   mise sous CTM '), ..._oui(null)]
      ]),
    ]),
    RangeeForm([
      CelluleForm([
        [_x('Si syphilis positif : traitement '), ..._oui(null)]
      ]),
    ]),
  ];
}

// ------------------------------------------------------------------------------------------------------------------------------------------
// Page 2 — SOINS PRÉVENTIFS ET PROMOTIONNELS, CONSULTATION PRÉNATALE
// ------------------------------------------------------------------------------------------------------------------------------------------
List<BlocPiece> _page2(Fiche d, List<Fiche> cpn) {
  final vat = (d['vat'] as Map?) ?? const {};
  final droits = (d['droits'] as Map?) ?? const {};
  final plan = (d['plan'] as Map?) ?? const {};
  bool droit(int i) => droits['$i'] == true || droits[i] == true;
  bool planOk(int i) => plan['$i'] == true;
  final classes = [for (final c in (d['classesMeres'] as List? ?? const [])) '$c'];
  final dr = matDroitsFondamentaux;
  final pl = matPlanAccouchement;
  final visites = [for (final g in cpn) for (final v in ((g['visites'] as List?) ?? const [])) (v as Map).cast<String, Object?>()];
  const nCol = 6;
  final grille = matGrilleCpn;
  String val(Fiche v, String code) {
    final x = v[code];
    return x == null || x == '' ? '' : (x is bool ? (x ? 'Oui' : 'Non') : matTexteNombre(x));
  }

  final lignesCpn = <LigneFormulaire>[
    RangeeForm([_titre('CONSULTATION PRÉNATALE')]),
    RangeeForm([_lv('Date de la 1ʳᵉ visite :', visites.isEmpty ? null : matDateFR(visites.first['date']), mm: 30)]),
    RangeeForm([
      CelluleForm([[_x('CONSULTATIONS', gras: true)]], flex: 7, centre: true, taille: 7),
      for (var i = 0; i < nCol; i++) CelluleForm([[_x(i < 2 ? '1ᵉʳ trimestre' : (i < 4 ? '2ᵉ trimestre' : '3ᵉ trimestre'), gras: true)]], flex: 2, centre: true, taille: 5.5),
    ]),
    RangeeForm([
      CelluleForm([[_x('Visite n°')]], flex: 7, taille: 6.5),
      for (var i = 0; i < nCol; i++) CelluleForm([[_x(i < visites.length ? '${visites[i]['n'] ?? i + 1}' : '')]], flex: 2, centre: true, taille: 6.5),
    ]),
    RangeeForm([
      CelluleForm([[_x('Date')]], flex: 7, taille: 6.5),
      for (var i = 0; i < nCol; i++) CelluleForm([[_x(i < visites.length && matVrai(visites[i]['date']) ? matDateFR(visites[i]['date']) : '')]], flex: 2, centre: true, taille: 5.5),
    ]),
    for (final g in grille)
      RangeeForm([
        CelluleForm([[_x('${g['libelle']}')]], flex: 7, taille: 6.5),
        for (var i = 0; i < nCol; i++) CelluleForm([[_x(i < visites.length ? val(visites[i], '${g['code']}') : '')]], flex: 2, centre: true, taille: 6),
      ]),
  ];

  return [
    BlocFormulaire([
      RangeeForm([_titre('SOINS PRÉVENTIFS ET PROMOTIONNELS')]),
      RangeeForm([
        CelluleForm([
          [_x('VACCINATION', gras: true)],
          for (final v in const ['VAT1', 'VAT2', 'VAT3', 'VAT4', 'VAT5']) [_x('$v : '), _p(matVrai(vat[v]) ? matDateFR(vat[v]) : null, 40)],
          [_x('Femme enceinte déjà protégée : '), ..._oui(null)],
        ], flex: 5, taille: 7.5),
        CelluleForm([
          [_x('VULGARISATION DES DIX DROITS FONDAMENTAUX', gras: true)],
          for (var i = 0; i < dr.length; i++) [_x('${i + 1}- ${dr[i]}  '), _k('', droit(i))],
        ], flex: 7, taille: 6.5),
      ]),
      RangeeForm([
        CelluleForm([
          [_x('PLAN POUR L’ACCOUCHEMENT', gras: true)],
          for (var i = 0; i < pl.length; i++) [_x('${pl[i]}  '), _k('', planOk(i))],
        ], flex: 5, taille: 7),
        CelluleForm([
          [_x('AUTRES SOINS PROMOTIONNELS', gras: true)],
          [_x('1- Informations sur la PF : '), _p(d['infoPF'], 40)],
          [_x('2- Référence pour CPN : '), _p(d['referenceCPN'], 40)],
          [_x('3- Référence pour accouchement : '), _p(d['referenceAccouchement'], 30)],
          [_x('4- Classe des mères : ', gras: true)],
          for (final c in const ['1ᵉʳ trimestre', '2ᵉ trimestre', '3ᵉ trimestre', 'Accouchée récente', 'Accouchée tardive']) [_x('$c  '), _k('', classes.any((x) => c.contains(x.split(' ').first) || x.contains(c.split(' ').first)))],
        ], flex: 7, taille: 7),
      ]),
    ]),
    BlocFormulaire(lignesCpn, serre: true),
  ];
}

// ------------------------------------------------------------------------------------------------------------------------------------------
// Page 3 — ÉTAT DU NOUVEAU-NÉ, SOINS, DÉLIVRANCE, SENSIBILISATION, ISSUE (le feuillet, redressé : il se lit à l'endroit)
// ------------------------------------------------------------------------------------------------------------------------------------------
List<LigneFormulaire> _page3(Fiche? a, Fiche? n) {
  final vivant = n == null ? null : matVrai(n['vivant']);
  int? apg(String k) => n == null ? null : int.tryParse('${n[k] ?? ''}');
  final mode = '${a?['modeDelivrance'] ?? ''}'.toLowerCase();
  final criteres = const [
    ('Fréquence cardiaque', 'Absente', '< 100', '> 100'),
    ('Respiration', 'Absente', 'Faible', 'Normale'),
    ('Tonus', 'Absent', 'Mou', 'Normal'),
    ('Couleur', 'Pâle', 'Cyanosé', 'Rosé'),
    ('Réflexe', 'Absent', 'Faible', 'Normal'),
  ];
  Object? oui(Object? v) => v;
  return [
    RangeeForm([_titre('ÉTAT DU NOUVEAU-NÉ', flex: 7), _titre('SOINS DU NOUVEAU-NÉ', flex: 5)]),
    GroupeForm([
      RangeeForm([
        CelluleForm([
          [_x('Vivant : '), ..._oui(vivant)],
          [_x('Respiration spontanée : '), ..._oui(null)],
          [_x('Durée : '), _p('', 12), _x('   Ictère du nouveau-né : '), ..._oui(null)],
        ], flex: 1),
      ]),
      RangeeForm([
        _lv('Sexe', n == null ? null : (n['sexe'] == 'F' ? 'F' : 'M'), mm: 6),
        _lv('Poids (kg)', n?['poids'], mm: 8),
        _lv('Taille (cm)', n?['taille'], mm: 8),
        _lv('PT (cm)', n?['pt'], mm: 8),
        _lv('PC (cm)', n?['pc'], mm: 8),
      ]),
      RangeeForm([
        CelluleForm([[_x('APGAR', gras: true)]], flex: 3, taille: 7),
        for (final t in const ['0', '1', '2']) CelluleForm([[_x(t, gras: true)]], flex: 3, centre: true, taille: 7),
        for (final t in const ['1ʳᵉ mn', '5ᵉ mn', '10ᵉ mn']) CelluleForm([[_x(t, gras: true)]], flex: 2, centre: true, taille: 6),
      ]),
      for (final c in criteres)
        RangeeForm([
          CelluleForm([[_x(c.$1)]], flex: 3, taille: 7),
          for (final t in [c.$2, c.$3, c.$4]) CelluleForm([[_x(t)]], flex: 3, centre: true, taille: 6.5),
          for (final k in const ['apgar1', 'apgar5', 'apgar10']) CelluleForm([[_x(apg(k) == null ? '' : '')]], flex: 2, centre: true),
        ]),
      RangeeForm([
        CelluleForm([[_x('Total', gras: true)]], flex: 12, centre: true, taille: 7),
        for (final k in const ['apgar1', 'apgar5', 'apgar10']) CelluleForm([[_x(apg(k) == null ? '' : '${apg(k)}', gras: true)]], flex: 2, centre: true),
      ]),
      RangeeForm([
        CelluleForm([
          [_x('Mort-né frais : '), _k('1ᵉʳ degré', false), _x(' '), _k('2ᵉ degré', false), _x(' '), _k('3ᵉ degré', false)],
          [_x('Mort-né macéré : '), _k('1ᵉʳ degré', false), _x(' '), _k('2ᵉ degré', false), _x(' '), _k('3ᵉ degré', false)],
        ]),
      ]),
      RangeeForm([
        CelluleForm([
          [_x('Anomalies : '), ..._oui(null), _x('  si oui, préciser : '), _p('', 40)],
          [_x('Carte infantile remplie : '), ..._oui(null)],
        ]),
      ]),
    ], CelluleForm([
      [_x('Enfant ayant bénéficié de mise au sein précoce : '), ..._oui(null)],
      [_x('Collyre (une seule fois) : '), ..._oui(n == null ? null : n['collyre'])],
      [_x('Vitamine K1 : 1 mg (IM) '), ..._oui(n == null ? null : n['vitK1'])],
      [_x('K1 : 2 mg (orale) '), ..._oui(null)],
      [_x('ARV si mère séropositive : '), ..._oui(null)],
      [_x('Examen systématique du nouveau-né : '), ..._oui(null)],
    ], taille: 7.5), flexGauche: 7, flexDroite: 5),
    RangeeForm([_titre('DÉLIVRANCE', flex: 4), _titre('SENSIBILISATION', flex: 4), _titre('ISSUE', flex: 3)]),
    RangeeForm([
      CelluleForm([
        [_x('Naturelle : '), ..._oui(a == null ? null : mode.contains('natur'))],
        [_x('Artificielle : '), ..._oui(a == null ? null : mode.contains('artif'))],
        [_x('Assistée (GATPA) : '), ..._oui(a == null ? null : mode.contains('assist'))],
        [_x('Ocytocine 10 UI à la 1ʳᵉ mn : '), ..._oui(null)],
        [_x('Traction contrôlée : '), ..._oui(null)],
        [_x('Massage utérin : '), ..._oui(null)],
        [_x('Hémorragie : '), ..._oui(a == null ? null : a['hemorragie'])],
        [_x('Quantité de sang : '), _p(a == null ? null : a['quantiteSang'], 12), _x(' ml')],
        [_x('Heure de délivrance : '), _p(a == null ? null : matDateHeure(a['dateHeure']), 25)],
      ], flex: 4, taille: 7),
      CelluleForm([
        [_x('PF : '), ..._oui(null)],
        [_x('Si oui, méthode choisie : '), _p('', 25)],
        [_x('Acceptation : '), ..._oui(null)],
        [_x('Allaitement : '), ..._oui(null)],
        [_x('CPON 1 : '), ..._oui(null)],
        [_x('CPON 2 : '), ..._oui(null)],
        [_x('CPON 3 : '), ..._oui(null)],
        [_x('Vitamine A à l’accouchée : '), ..._oui(null)],
        [_x('Fer / folates : '), ..._oui(null)],
      ], flex: 4, taille: 7),
      CelluleForm([
        [_x('Femme référée : '), ..._oui(a == null ? null : a['femmeReferee'])],
        [_x('Femme décédée : '), ..._oui(a == null ? null : a['femmeDecedee'])],
        [_x('Nouveau-né référé : '), ..._oui(null)],
        [_x('Nouveau-né décédé : '), ..._oui(vivant == null ? null : !vivant)],
      ], flex: 3, taille: 7),
    ]),
    RangeeForm([_titre('PLACENTA')]),
    RangeeForm([
      CelluleForm([
        [_x('Examen de la face maternelle', gras: true)],
        [_x('Cotylédons intacts : '), ..._oui(null)],
        [_x('Présence de cupule : '), ..._oui(null)],
      ], flex: 1, taille: 7),
      CelluleForm([
        [_x('Examen de la face fœtale', gras: true)],
        [_x('Insertion du cordon : '), _p('', 20)],
        [_x('Grand côté : '), _p('', 8), _x(' cm   Petit côté : '), _p('', 8), _x(' cm')],
        [_x('Longueur du cordon : '), _p('', 8), _x(' cm')],
      ], flex: 1, taille: 7),
      CelluleForm([
        [_x('Poids du placenta : '), _p('', 12), _x(' g')],
      ], flex: 1, taille: 7),
    ]),
  ];
}

// ------------------------------------------------------------------------------------------------------------------------------------------
// Page 4 — FICHE DE SURVEILLANCE INTÉGRÉE DE L'ACCOUCHÉE ET DU NOUVEAU-NÉ
// ------------------------------------------------------------------------------------------------------------------------------------------
const _temps = ['15 mn*', '30 mn*', '45 mn*', '60 mn*', '1 H', '1 H 15', '1 H 30', '1 H 45', '2 H', '2 H 15', '2 H 30', '2 H 45', '3 H', '4 H', '5 H', '6 H', 'J1 M', 'J1 S', 'J2 M', 'J2 S'];

List<BlocPiece> _page4(Fiche d, Fiche? a) {
  final releves = [for (final r in (((a?['surveillance'] as Map?)?['releves']) as List? ?? const [])) (r as Map).cast<String, Object?>()];
  String norm(String s) => s.toLowerCase().replaceAll(RegExp(r'[\s*]'), '');
  // Chaque relevé va dans la colonne de son « temps » ; un relevé dont le temps n'est pas celui d'une colonne prend la première colonne libre (ordre de saisie).
  final parColonne = <String, Map<String, Object?>>{};
  final sansColonne = <Map<String, Object?>>[];
  for (final r in releves) {
    final col = _temps.where((t) => norm(t) == norm('${r['temps']}')).firstOrNull;
    if (col != null && !parColonne.containsKey(col)) {
      parColonne[col] = r;
    } else {
      sansColonne.add(r);
    }
  }
  for (final r in sansColonne) {
    final libre = _temps.where((t) => !parColonne.containsKey(t)).firstOrNull;
    if (libre != null) parColonne[libre] = r;
  }
  Map<String, Object?>? pourTemps(String t) => parColonne[t];

  String cellule(String t, String groupe, String cle) {
    final r = pourTemps(t);
    final g = r?[groupe];
    if (g is! Map) return '';
    final v = g[cle];
    return v == null || v == '' ? '' : matTexteNombre(v);
  }

  CelluleForm lab(String t, {int flex = 6}) => CelluleForm([[_x(t)]], flex: flex, taille: 6);
  List<LigneFormulaire> lignes(String groupe, List<(String, String)> items) => [
        for (final (lib, cle) in items)
          RangeeForm([
            lab(lib),
            for (final t in _temps) CelluleForm([[_x(cle.isEmpty ? '' : cellule(t, groupe, cle))]], flex: 2, centre: true, taille: 5.5, hauteurMm: 5.5),
          ]),
      ];
  final entete = RangeeForm([
    CelluleForm([[_x('ÉLÉMENTS', gras: true)]], flex: 6, centre: true, taille: 6.5),
    for (final t in _temps) CelluleForm([[_x(t, gras: true)]], flex: 2, centre: true, taille: 4.8),
  ]);
  const heures = ['H4', 'H8', 'H12', 'H16', 'H20', 'H24'];
  const nn = ['Température', 'Fréquence respiration', 'Coloration (rose, pâle, cyanose)', 'Ictère', 'État neurologique (éveil, tonus, réflexes archaïques)', 'Émission d’urines', 'Émission méconium', 'Saignement du cordon ombilical', 'Comportement au sein'];
  return [
    const BlocTexte('FICHE DE SURVEILLANCE INTÉGRÉE DE L’ACCOUCHÉE ET DU NOUVEAU-NÉ', gras: true),
    BlocFormulaire([
      RangeeForm([_lv('Nom et prénoms de l’accouchée :', d['patient'], mm: 60, flex: 3), _lv('Nom et heure de naissance :', null, mm: 30, flex: 2)]),
      RangeeForm([_lv('Date d’entrée :', matVrai(d['dateEntree']) ? matDateFR(d['dateEntree']) : null, mm: 25), _lv('Date de sortie :', null, mm: 25), _lv('Durée de séjour :', null, mm: 20)]),
      RangeeForm([_lv('Sage-femme / infirmière responsable de la surveillance :', d['sageFemme'], mm: 60)]),
    ]),
    BlocFormulaire([
      entete,
      RangeeForm([CelluleForm([[_x('MÈRE', gras: true)]], taille: 7, centre: true)]),
      ...lignes('mere', const [
        ('Pouls', 'pouls'),
        ('TA', 'ta'),
        ('Température', 'temperature'),
        ('Respiration', 'respiration'),
        ('Écoulement vulvaire', 'ecoulement'),
        ('Globe de sécurité', 'globe'),
        ('Réactions psychologiques', 'reactions'),
      ]),
      RangeeForm([CelluleForm([[_x('BÉBÉ', gras: true)]], taille: 7, centre: true)]),
      ...lignes('bebe', const [
        ('Température', 'temperature'),
        ('Coloration (rose, pâle, cyanose)', 'coloration'),
        ('Fréquence respiratoire (normale / difficile)', 'respiration'),
        ('Saignement du cordon ombilical (normale / non)', 'cordon'),
        ('Allaitement régulier (oui / non)', 'allaitement'),
        ('Vitamine K1 au bébé (oui / non)', 'vitK1'),
        ('Pansement ombilical', 'pansement'),
        ('Autres soins', 'autres'),
      ]),
    ]),
    BlocFormulaire([
      RangeeForm([
        CelluleForm([[_x('ÉLÉMENTS DE SURVEILLANCE / NOUVEAU-NÉ', gras: true)]], flex: 6, centre: true, taille: 6.5),
        CelluleForm([[_x('J1 — Date : ', gras: true), _p('', 18)]], flex: 6, taille: 6.5),
        CelluleForm([[_x('J2 — Date : ', gras: true), _p('', 18)]], flex: 6, taille: 6.5),
      ]),
      RangeeForm([
        CelluleForm([[_x('HEURES', gras: true)]], flex: 6, centre: true, taille: 6.5),
        for (var j = 0; j < 2; j++)
          for (final h in heures) CelluleForm([[_x(h, gras: true)]], flex: 1, centre: true, taille: 6),
      ]),
      for (final lib in nn)
        RangeeForm([
          CelluleForm([[_x(lib)]], flex: 6, taille: 6),
          for (var j = 0; j < 2; j++)
            for (var h = 0; h < heures.length; h++) CelluleForm([[_x('')]], flex: 1, hauteurMm: 5.5),
        ]),
    ]),
    const BlocTexte('La prise des constantes n’est obligatoire que dans les colonnes contenant un astérisque*', gras: true),
  ];
}

// ------------------------------------------------------------------------------------------------------------------------------------------
// Page 5 — PARTOGRAPHIE
// ------------------------------------------------------------------------------------------------------------------------------------------
List<BlocPiece> _page5(Fiche d, Fiche? a, Fiche? p) {
  final gest = d['gestite'] != null ? _n(d['gestite']) : (p?['gestite'] != null ? _n(p!['gestite']) : null);
  final par = d['parite'] != null ? _n(d['parite']) : (p?['parite'] != null ? _n(p!['parite']) : null);
  return [
    const BlocTexte('PARTOGRAPHIE', gras: true),
    BlocFormulaire([
      RangeeForm([_titre('RENSEIGNEMENTS GÉNÉRAUX')]),
      RangeeForm([_lv('Nom et prénoms :', d['patient'], mm: 50, flex: 4), _lv('Âge :', d['age'], mm: 8), _lv('Âge gestationnel :', null, mm: 12, flex: 2), _lv('Gestité :', gest, mm: 6)]),
      RangeeForm([_lv('Parité :', par, mm: 6), _lv('Poids :', null, mm: 10), _lv('Date et heure de la rupture des membranes :', null, mm: 30, flex: 3)]),
      RangeeForm([_lv('Date et heure d’admission :', matVrai(d['dateEntree']) ? matDateFR(d['dateEntree']) : null, mm: 30, flex: 2), _lv('Date et heure de l’accouchement :', a == null ? null : matDateHeure(a['dateHeure']), mm: 30, flex: 3)]),
      RangeeForm([_lv('Numéro du dossier :', d['numeroDossier'], mm: 25, flex: 2), _lv('Nom de l’accoucheur :', p?['accoucheur'] ?? a?['sageFemme'], mm: 35, flex: 3), _lv('Qualification :', null, mm: 15, flex: 2)]),
    ]),
    BlocDessin(186, 200, _partogramme(p)),
  ];
}

num? _num(Object? v) => v is num ? v : num.tryParse('${v ?? ''}'.replaceAll(',', '.'));

List<PrimDessin> _partogramme(Fiche? p) {
  const x0 = 24.0, col = 8.0, w = 96.0;
  final out = <PrimDessin>[];
  final mesures = [for (final x in ((p?['mesures'] as List?) ?? const [])) (x as Map).cast<String, Object?>()];

  // Les bandes (haut, hauteur) et leur pas horizontal : la grille de 12 heures.
  const bcfH = 36.0, liqH = 6.0, dilH = 50.0, heuH = 5.0, cuH = 15.0, oxyH = 9.0, medH = 18.0, ptH = 36.0, tH = 5.0, uH = 15.0;
  const bcfT = 0.0, liqT = bcfT + bcfH, dilT = liqT + liqH, heuT = dilT + dilH, cuT = heuT + heuH, oxyT = cuT + cuH, medT = oxyT + oxyH, ptT = medT + medH, tT = ptT + ptH, uT = tT + tH;
  void bande(double top, double h, {int rangees = 0}) {
    out.add(RectD(x0, top, w, h, epaisseur: 0.35));
    for (var i = 1; i < 12; i++) {
      out.add(TraitD(x0 + i * col, top, x0 + i * col, top + h, epaisseur: 0.12, gris: 0.45));
    }
    for (var i = 1; i < rangees; i++) {
      out.add(TraitD(x0, top + i * h / rangees, x0 + w, top + i * h / rangees, epaisseur: 0.12, gris: 0.45));
    }
  }

  bande(bcfT, bcfH, rangees: 12);
  bande(liqT, liqH);
  bande(dilT, dilH, rangees: 10);
  bande(heuT, heuH);
  bande(cuT, cuH, rangees: 5);
  bande(oxyT, oxyH, rangees: 2);
  bande(medT, medH, rangees: 4);
  bande(ptT, ptH, rangees: 12);
  bande(tT, tH);
  bande(uT, uH, rangees: 3);

  // Échelles et libellés de gauche.
  out.add(const TexteD(0, bcfT + 3, 'Bruits du', taille: 6.5, gras: true));
  out.add(const TexteD(0, bcfT + 7, 'cœur fœtal (•)', taille: 6.5, gras: true));
  for (var v = 200; v >= 80; v -= 20) {
    out.add(TexteD(x0 - 7, bcfT + (200 - v) / 10 * 3, '$v', taille: 5));
  }
  out.add(const TexteD(0, liqT + 3, 'Liquide amniotique', taille: 5.5));
  for (var c = 10; c >= 0; c -= 2) {
    out.add(TexteD(x0 - 4, dilT + (10 - c) * 5, '$c', taille: 5));
  }
  out.add(const TexteD(0, dilT + 20, 'Col (cm)', taille: 5.5));
  out.add(const TexteD(0, dilT + 23.5, '[Tracer un ×]', taille: 5));
  out.add(const TexteD(0, dilT + 32, 'Descente de la tête', taille: 5));
  out.add(const TexteD(0, dilT + 35.5, '[Tracer un O]', taille: 5));
  for (var i = 1; i <= 12; i++) {
    out.add(TexteD(x0 + (i - 0.5) * col, heuT + 2.6, '$i', taille: 5.5, centre: true));
  }
  out.add(const TexteD(0, heuT + 2.6, 'Nombre d’heures', taille: 5));
  out.add(const TexteD(0, cuT + 5, 'Nombre de contractions', taille: 5));
  out.add(const TexteD(0, cuT + 8.5, 'par 10 minutes', taille: 5));
  for (var i = 1; i <= 5; i++) {
    out.add(TexteD(x0 - 3, cuT + cuH - (i - 0.5) * cuH / 5, '$i', taille: 5));
  }
  out.add(const TexteD(0, oxyT + 4.5, 'Unités d’ocytocine / gouttes', taille: 5));
  out.add(const TexteD(0, medT + 6, 'Médicaments prescrits', taille: 5));
  out.add(const TexteD(0, medT + 9.5, 'et liquides IV', taille: 5));
  out.add(const TexteD(0, ptT + 14, 'Pouls (•)', taille: 5.5));
  out.add(const TexteD(0, ptT + 20, 'TA (↕)', taille: 5.5));
  for (var v = 180; v >= 60; v -= 20) {
    out.add(TexteD(x0 - 7, ptT + (180 - v) / 10 * 3, '$v', taille: 5));
  }
  out.add(const TexteD(0, tT + 2.6, 'T °C', taille: 5.5));
  out.add(const TexteD(0, uT + 2.5, 'Urines : protéinurie', taille: 5));
  out.add(const TexteD(0, uT + 7.5, 'Acétonurie', taille: 5));
  out.add(const TexteD(0, uT + 12.5, 'Volume', taille: 5));

  // Les zones de la dilatation (alerte à 4 cm, action 4 h plus tard) : tirées de la première mesure à 4 cm ou plus.
  final dilatations = [for (final m in mesures) (h: _num(m['heure']), c: _num(m['dilatation']))].where((x) => x.h != null && x.c != null).toList();
  var h0 = 0.0;
  for (final x in dilatations) {
    if (x.c! >= 4) {
      h0 = x.h!.toDouble();
      break;
    }
  }
  double px(double h) => x0 + h.clamp(0, 12) * col;
  double pyDil(double cm) => dilT + (10 - cm.clamp(0, 10)) * 5;
  void ligne(double hDebut, String nom) {
    final fin = (hDebut + 6).clamp(0, 12) as double;
    out.add(TraitD(px(hDebut), pyDil(4), px(fin), pyDil(4 + (fin - hDebut)), epaisseur: 0.5));
    out.add(TexteD(px(hDebut) + 1, dilT + 2.2, nom, taille: 4.8));
  }

  ligne(h0, 'Zone d’attention');
  ligne(h0 + 4, 'Zone d’action');

  for (final m in mesures) {
    final h = _num(m['heure'])?.toDouble();
    if (h == null) continue;
    final cm = _num(m['dilatation']);
    if (cm != null) out.add(CroixD(px(h), pyDil(cm.toDouble()), 1.4));
    final ds = _num(m['descente']);
    if (ds != null) out.add(CercleD(px(h), pyDil(5 - ds.toDouble()), 1.3));
    final bdf = _num(m['bdf']);
    if (bdf != null) out.add(CercleD(px(h), bcfT + (200 - bdf.toDouble().clamp(80, 200)) / 10 * 3, 0.7, plein: true));
    final cu = _num(m['contractions']);
    if (cu != null && cu > 0) {
      final n = cu.toDouble().clamp(1, 5);
      out.add(RectD(x0 + h.floor().clamp(0, 11) * col, cuT + cuH - n * cuH / 5, col, n * cuH / 5, epaisseur: 0.1, remplissage: 0.6));
    }
    final pouls = _num(m['pouls']);
    if (pouls != null) out.add(CercleD(px(h), ptT + (180 - pouls.toDouble().clamp(60, 180)) / 10 * 3, 0.7, plein: true));
    final ta = '${m['ta'] ?? ''}'.split('/');
    if (ta.length == 2) {
      final s = _num(ta[0]), di = _num(ta[1]);
      if (s != null && di != null) {
        double y(num v) => ptT + (180 - v.toDouble().clamp(60, 180)) / 10 * 3;
        out.add(TraitD(px(h), y(s), px(h), y(di), epaisseur: 0.4));
      }
    }
    final liq = '${m['liquide'] ?? ''}'.trim();
    if (liq.isNotEmpty) out.add(TexteD(px(h) + 0.5, liqT + 3, liq.substring(0, liq.length > 2 ? 2 : liq.length), taille: 5));
  }

  // La légende, les actions et le résumé (colonne de droite).
  const lx = 126.0;
  out.add(const TexteD(lx, 6, 'LÉGENDE', taille: 7, gras: true));
  const legende = [
    '* LA : liquide amniotique',
    'I : PDE intacte',
    'C : clair',
    'M : méconial, purée de pois',
    'S : sanglant / hématique',
    'V : jus de viande',
    'J : jaunâtre',
    '* Chevauchement',
    '0 : pas de chevauchement, sutures palpables',
    '1 : apposition des os du crâne',
    '2 : chevauchement réductible',
    '3 : chevauchement irréductible',
    '* Descente de la tête fœtale',
    '5 travers de doigts : 5/5',
    '4 travers de doigts : 4/5',
    '3 travers de doigts : 3/5',
    '2 travers de doigts : 2/5',
    '1 travers de doigts : 1/5',
  ];
  for (var i = 0; i < legende.length; i++) {
    out.add(TexteD(lx, 12 + i * 4.2, legende[i], taille: 4.8));
  }
  out.add(RectD(lx - 1.5, 2, 61.5, 12 + legende.length * 4.2 - 2, epaisseur: 0.2));
  const cuY = 95.0;
  out.add(const TexteD(lx, cuY, '* CU : contractions utérines', taille: 5.5, gras: true));
  out.add(const RectD(lx, cuY + 3, 6, 3.5, remplissage: 0.95));
  out.add(const TexteD(lx + 8, cuY + 4.8, '< 20 secondes', taille: 5));
  out.add(const RectD(lx, cuY + 7.5, 6, 3.5, remplissage: 0.7));
  out.add(const TexteD(lx + 8, cuY + 9.3, '20 – 40 secondes', taille: 5));
  out.add(const RectD(lx, cuY + 12, 6, 3.5, remplissage: 0.3));
  out.add(const TexteD(lx + 8, cuY + 13.8, '> 40 secondes', taille: 5));
  const acY = 115.0;
  out.add(const TexteD(lx, acY, '* Actions / codes', taille: 5.5, gras: true));
  const actions = [
    ('Rupture artificielle de la PDE', '1'),
    ('Antispasmodique', '2'),
    ('Ocytocine', '3'),
    ('Épisiotomie', '4'),
    ('Ventouse / forceps', '5'),
    ('Référence', '6'),
    ('Césarienne / laparotomie', '7'),
  ];
  for (var i = 0; i < actions.length; i++) {
    out.add(TexteD(lx, acY + 5 + i * 4.4, actions[i].$1, taille: 4.8));
    out.add(TexteD(lx + 52, acY + 5 + i * 4.4, actions[i].$2, taille: 4.8));
  }
  const rY = 152.0;
  out.add(RectD(lx - 1.5, rY - 3, 61.5, 38, epaisseur: 0.3));
  out.add(const TexteD(lx, rY, 'RÉSUMÉ DE L’ACCOUCHEMENT', taille: 5.5, gras: true));
  final resume = '${p?['resume'] ?? ''}';
  if (resume.isNotEmpty) {
    for (var i = 0; i < 6; i++) {
      final seg = resume.length > i * 38 ? resume.substring(i * 38, resume.length < (i + 1) * 38 ? resume.length : (i + 1) * 38) : '';
      if (seg.isNotEmpty) out.add(TexteD(lx, rY + 5 + i * 4.6, seg, taille: 4.8));
    }
  }
  return out;
}
