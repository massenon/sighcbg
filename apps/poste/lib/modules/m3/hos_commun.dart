import 'package:flutter/material.dart';
import 'package:sigh_domaine/sigh_domaine.dart';

import '../../core/jetons_shell.dart';
import '../../donnees/magasin.dart';
import '../../kit/kit.dart';
import '../m2/praticiens_commun.dart';

/// Briques communes aux écrans de l'hospitalisation (M3) : listes de choix tirées du magasin, lecture des dates et heures, solde d'un patient.
/// Les règles chiffrées vivent dans `packages/domaine/lib/src/hospitalisation/hos_regles.dart`.

/// `optionsPatients()` : le répertoire trié par code, « code — nom prénom ».
List<OptionChamp> optionsPatientsHos(Magasin m) => [
      for (final p in trierPar(m.collection('patients').actives, (p) => p['code']))
        OptionChamp('${p['code']}', '${p['code']} — ${p['nom']} ${p['prenom']}')
    ];

/// `optionsInfirmiersNom()` (E361) : infirmiers, sages-femmes et aides-soignantes, valeur = NOM (jamais l'identifiant du soignant).
/// Depuis le 06/12/2026 : soignants habilités ET personnel saisi en RH, les fonctions paramédicales lues du domaine (`praticiens_commun.dart`).
List<OptionChamp> optionsInfirmiersNom(Magasin m) => optionsPraticiensParNom(m, praticienParamedical, avecPoste: true, personnelDabord: true);

/// `optionsMedecinsObs()` : les médecins, valeur = nom.
List<OptionChamp> optionsMedecinsHos(Magasin m) => optionsPraticiensParNom(m, praticienEstMedecin, personnelDabord: true);

/// `soldePatient(patientId)` : la somme des reliquats des factures du patient (RG-06 : la sortie suppose un solde apuré).
num soldePatient(Magasin m, Object? patientId) {
  num s = 0;
  for (final f in m.collection('factures').actives) {
    if (f['patientId'] == patientId) {
      final r = f['reliquat'];
      s += r is num ? r : (num.tryParse('${r ?? ''}') ?? 0);
    }
  }
  return s;
}

/// `C.toDate` puis heure LOCALE : la maquette affiche l'heure du poste (Bénin, UTC+1), pas l'heure UTC stockée.
DateTime? dateHosLocale(Object? v) => hosVersDate(v)?.toLocal();

/// `C.dateFR(d) + ' ' + C.heure(d)` : « 15/08/2026 09h00 ».
String dateHeureCourte(Object? v) {
  final d = dateHosLocale(v);
  return d == null ? '' : '${dateFR(d)} ${heure(d)}';
}

String heureDe(Object? v) {
  final d = dateHosLocale(v);
  return d == null ? '' : heure(d);
}

/// `C.dateFR` d'une date ISO ou d'un horodatage (vide si illisible).
String jourFR(Object? v) {
  final d = hosVersDate(v);
  return d == null ? '' : dateFR(d);
}

/// Un champ « date » + un champ « HH:mm » → l'horodatage ISO (UTC) que la maquette enregistre pour un `datetime-local` (heure locale du poste).
/// Le kit n'a pas de sélecteur d'heure : l'heure se saisit en `HH:mm` (limite dite, E367).
DateTime? versHorodatage(Object? date, Object? hhmm) {
  final d = RegExp(r'^(\d{4})-(\d{2})-(\d{2})').firstMatch('${date ?? ''}');
  final h = RegExp(r'^(\d{1,2}):(\d{2})$').firstMatch('${hhmm ?? ''}'.trim());
  if (d == null || h == null) return null;
  final hh = int.parse(h[1]!), mm = int.parse(h[2]!);
  if (hh > 23 || mm > 59) return null;
  return DateTime(int.parse(d[1]!), int.parse(d[2]!), int.parse(d[3]!), hh, mm);
}

/// Validation d'un champ « HH:mm ».
String? validerHeure(Object? v, Map<String, Object?> _) =>
    RegExp(r'^([01]?\d|2[0-3]):[0-5]\d$').hasMatch('${v ?? ''}'.trim())
        ? null
        : 'Heure attendue au format HH:mm.';

String pad2(int n) => n.toString().padLeft(2, '0');

String hhmm(DateTime d) => '${pad2(d.hour)}:${pad2(d.minute)}';

/// Deux cartes côte à côte dès 1024 px (`K.charts`), l'une sous l'autre en dessous.
Widget deuxColonnes(Widget a, Widget b) => LayoutBuilder(builder: (_, k) {
      final l = k.maxWidth >= 1024 ? (k.maxWidth - 16) / 2 : k.maxWidth;
      return Wrap(spacing: 16, runSpacing: 16, children: [
        SizedBox(width: l, child: a),
        SizedBox(width: l, child: b),
      ]);
    });

/// Texte à chasse fixe (références, codes dossier).
Widget texteMono(String t, {Color? couleur, FontWeight? poids}) => Text(t,
    style: TextStyle(
        fontFamily: 'LiberationMono',
        fontSize: 12,
        fontWeight: poids,
        color: couleur ?? JetonsShell.slate700));

// --- Praticiens actifs et CIM-10 (Direction, 07/12/2026) -------------------------------------------------------------------------------------

/// Le praticien est-il un agent SORTI (départ clôturé en RH : `statutEmploi` « sorti » ou date de sortie écrite) ? Un agent sorti n'est jamais proposé.
bool praticienSorti(Magasin m, Fiche p) {
  final id = '${p['personnelId'] ?? (p['origine'] == 'personnel' ? p['id'] : '')}';
  final a = id.isEmpty ? null : m.collection('personnel').parId(id);
  return a != null && (a['statutEmploi'] == 'sorti' || '${a['dateSortie'] ?? ''}'.trim().isNotEmpty);
}

/// Les MÉDECINS ACTIFS (lecture unique des praticiens, agents sortis exclus), valeur = nom : le médecin responsable d'une admission, le rédacteur d'un CRH.
List<OptionChamp> optionsMedecinsActifsHos(Magasin m) => [
      for (final p in praticiens(m, personnelDabord: true))
        if (praticienEstMedecin(p) && !praticienSorti(m, p)) OptionChamp('${p['nomComplet']}', libelleDePraticien(p))
    ];

/// Les options du RÉFÉRENTIEL des pathologies (CIM-10 ou nomenclature de la clinique, importé depuis « Pathologies & morbidité ») : vide tant qu'il n'est pas importé.
List<OptionChamp> optionsCim10(Magasin m) => [
      for (final p in trierPar(m.collection('pathologies').actives, (p) => p['code'])) OptionChamp('${p['code']}', '${p['code']} — ${p['libelle'] ?? ''}')
    ];

/// Les champs d'un DIAGNOSTIC CIM-10 : le code choisi au référentiel importé (s'il existe), sinon le code SAISI, et son libellé. Aucune nomenclature n'est fabriquée ici.
/// [colLibelle] : la largeur du libellé (pleine par défaut ; une demi-largeur met le code et le libellé sur une même ligne, Direction, 08/12/2026, « Nouveau décès »).
List<ChampDef> champsCim10(Magasin m, {String prefixe = 'cim10', String titre = 'Diagnostic (CIM-10)', ColChamp colLibelle = ColChamp.plein}) {
  final ref = optionsCim10(m);
  return [
    if (ref.isNotEmpty)
      ChampDef(nom: '${prefixe}Code', libelle: '$titre — code au référentiel', type: TypeChamp.select, options: [const OptionChamp('', '— hors référentiel —'), ...ref])
    else
      ChampDef(
          nom: '${prefixe}Code',
          libelle: '$titre — code',
          indicatif: 'ex. lettre + 2 chiffres',
          aide: 'Le référentiel des pathologies est vide : l’importer depuis « Pathologies & morbidité ». En attendant, saisir le code et le libellé.',
          valider: (v, _) => hosCodeCim10Forme(v) ? null : 'Code CIM-10 attendu : une lettre, deux chiffres, puis facultativement un point et une précision.'),
    ChampDef(nom: '${prefixe}Libelle', libelle: '$titre — libellé', col: colLibelle),
  ];
}

/// Le libellé du référentiel complète un code choisi sans libellé saisi.
Fiche completerCim10(Magasin m, Fiche v, {String prefixe = 'cim10'}) {
  final code = '${v['${prefixe}Code'] ?? ''}'.trim();
  if (code.isEmpty || '${v['${prefixe}Libelle'] ?? ''}'.trim().isNotEmpty) return v;
  final p = m.collection('pathologies').actives.where((x) => '${x['code']}' == code).firstOrNull;
  if (p != null) v['${prefixe}Libelle'] = p['libelle'];
  return v;
}
