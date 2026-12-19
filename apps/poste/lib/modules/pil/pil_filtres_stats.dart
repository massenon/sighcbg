import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sigh_domaine/sigh_domaine.dart';

import '../../kit/kit.dart';
import 'pil_commun.dart';

/// LES FILTRES AVANCÉS ET L'EXPORT DES ÉCRANS DE STATISTIQUES CLINIQUES (Direction, 05/12/2026 : « il manque des filtres avancés et des boutons d'export sur les statistiques
/// de la maternité, de l'imagerie, des consultations, du bloc, des hospitalisations… : voir les chiffres par période, par tranche d'âge »).
///
/// Rien n'est recalculé ici : les écrans FILTRENT les registres (période, sexe, tranche d'âge du patient, puis les axes propres à l'écran), puis rejouent les
/// fonctions `pil*` du domaine sur la population retenue ; filtre vide = registre entier, donc les chiffres d'avant. L'export écrit ce que l'écran montre,
/// par le même chemin que les tableaux (droit d'exporter, formats CSV et Excel, journal RG-12 sans le contenu).
typedef FichePil = Map<String, Object?>;

/// Les périodes prédéfinies du filtre : le code, puis le libellé. « Dates libres » ne pose rien : les bornes « Du » et « Au » se saisissent.
const List<(String, String)> pilPeriodesPredefinies = [
  ('', 'Toute la période'),
  ('30j', '30 derniers jours'),
  ('mois', 'Ce mois-ci'),
  ('mois-1', 'Mois précédent'),
  ('trim', 'Ce trimestre'),
  ('annee', 'Cette année'),
  ('annee-1', 'Année précédente'),
  ('perso', 'Dates libres'),
];

String _iso(DateTime d) => '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

/// Les bornes ISO (du, au) d'une période prédéfinie à la date [auj] ; `null` pour « Dates libres » et pour « Toute la période » (sans borne).
(String, String)? pilBornesPeriode(String code, DateTime auj) {
  final y = auj.year, m = auj.month;
  switch (code) {
    case 'jour':
      return (_iso(auj), _iso(auj));
    case 'semaine':
      // La semaine civile en cours, du lundi au dimanche.
      final lundi = DateTime(y, m, auj.day - (auj.weekday - 1));
      return (_iso(lundi), _iso(DateTime(lundi.year, lundi.month, lundi.day + 6)));
    case '30j':
      return (_iso(auj.subtract(const Duration(days: 29))), _iso(auj));
    case 'mois':
      return (_iso(DateTime(y, m, 1)), _iso(DateTime(y, m + 1, 0)));
    case 'mois-1':
      return (_iso(DateTime(y, m - 1, 1)), _iso(DateTime(y, m, 0)));
    case 'trim':
      final d = ((m - 1) ~/ 3) * 3 + 1;
      return (_iso(DateTime(y, d, 1)), _iso(DateTime(y, d + 3, 0)));
    case 'annee':
      return (_iso(DateTime(y, 1, 1)), _iso(DateTime(y, 12, 31)));
    case 'annee-1':
      return (_iso(DateTime(y - 1, 1, 1)), _iso(DateTime(y - 1, 12, 31)));
  }
  return null;
}

/// Le contrôleur d'un bandeau avancé : la période prédéfinie, les bornes « Du » et « Au », le sexe et la tranche d'âge du patient, puis les axes propres à l'écran.
ControleurFormulaire pilControleurAvance({bool sexe = true, List<ChampDef> extras = const [], String libelleSexe = 'Sexe', String libelleAge = 'Tranche d’âge'}) => ControleurFormulaire([
      ChampDef(nom: 'periode', libelle: 'Période', type: TypeChamp.select, options: [for (final p in pilPeriodesPredefinies) OptionChamp(p.$1, p.$2)]),
      const ChampDef(nom: 'du', libelle: 'Du', type: TypeChamp.date),
      const ChampDef(nom: 'au', libelle: 'Au', type: TypeChamp.date),
      if (sexe)
        ChampDef(nom: 'sexe', libelle: libelleSexe, type: TypeChamp.select, options: const [
          OptionChamp('', 'Deux sexes'),
          OptionChamp('F', 'Féminin'),
          OptionChamp('M', 'Masculin'),
        ]),
      ChampDef(nom: 'age', libelle: libelleAge, type: TypeChamp.select, options: [
        const OptionChamp('', 'Tous les âges'),
        for (final t in pilTranchesAgeExamens) OptionChamp(t.$1, t.$2),
      ]),
      ...extras,
    ]);

/// Un champ « choix » dont la première option dit « tous ».
ChampDef pilChampChoix(String nom, String libelle, String tous, Iterable<String> valeurs, {String Function(String)? etiquette}) =>
    ChampDef(nom: nom, libelle: libelle, type: TypeChamp.select, options: [
      OptionChamp('', tous),
      for (final v in valeurs) OptionChamp(v, etiquette?.call(v) ?? v),
    ]);

/// Le libellé lisible d'une modalité d'imagerie (le registre porte le code : `echographie`, `irm`…) ; une modalité inconnue garde son code, première lettre en capitale.
String pilLibelleModalite(String code) => switch (code) {
      'echographie' => 'Échographie',
      'radiographie' => 'Radiographie',
      'mammographie' => 'Mammographie',
      'scanner' => 'Scanner',
      'irm' => 'IRM',
      'ecg' => 'Électrocardiogramme (ECG)',
      _ => code.isEmpty ? code : '${code[0].toUpperCase()}${code.substring(1)}',
    };

/// Branche la période prédéfinie sur les bornes : choisir « Ce trimestre » pose « Du » et « Au » ; saisir une date à la main passe la période sur « Dates libres ».
/// À appeler une seule fois par contrôleur.
void pilLierPeriode(ControleurFormulaire f, DateTime Function() aujourdhui) {
  var enCours = false;
  var derniere = '${f['periode'] ?? ''}';
  f.addListener(() {
    if (enCours) return;
    final p = '${f['periode'] ?? ''}';
    final du = '${f['du'] ?? ''}', au = '${f['au'] ?? ''}';
    final att = pilBornesPeriode(p, aujourdhui());
    if (p != derniere) {
      derniere = p;
      if (p == 'perso') return;
      enCours = true;
      f.poser('du', att?.$1 ?? '');
      f.poser('au', att?.$2 ?? '');
      enCours = false;
      return;
    }
    final conforme = p == 'perso' || (att != null ? (att.$1 == du && att.$2 == au) : (du.isEmpty && au.isEmpty));
    if (!conforme) {
      enCours = true;
      derniere = 'perso';
      f.poser('periode', 'perso');
      enCours = false;
    }
  });
}

/// Le bandeau de filtres avancés : une carte, les champs, puis « Réinitialiser » (et les commandes de l'écran).
Widget pilBandeauAvance(ControleurFormulaire f, List<String> noms, {List<Widget> commandes = const []}) => pilBandeau(f, noms, colonnes: 4, commandes: [
      BoutonSigh(
          key: const Key('pil:toute-periode'),
          libelle: 'Réinitialiser les filtres',
          icone: LucideIcons.x,
          taille: TailleBouton.sm,
          variante: VarianteBouton.secondaire,
          onPressed: () {
            for (final n in noms) {
              f.poser(n, '');
            }
          }),
      ...commandes,
    ]);

/// Un filtre est-il posé ? (Au moins un champ du bandeau est renseigné.)
bool pilFiltreActif(ControleurFormulaire f, List<String> noms) => noms.any((n) => pilBorne(f, n).isNotEmpty);

/// Les axes du patient : son sexe et sa tranche d'âge.
class PilAxesPatient {
  const PilAxesPatient({this.sexe = '', this.age = ''});
  final String sexe, age;
  bool get actif => sexe.isNotEmpty || age.isNotEmpty;
}

PilAxesPatient pilAxes(ControleurFormulaire f) => PilAxesPatient(sexe: pilBorne(f, 'sexe'), age: pilBorne(f, 'age'));

Map<Object?, FichePil> pilParPatient(Iterable<FichePil> patients) => {for (final p in patients) p['id']: p};

/// L'âge en années révolues à [auj], ou `null` sans date de naissance.
int? pilAgePatient(FichePil? p, DateTime auj) => p != null && pilVrai(p['dateNaissance']) ? pilAge(p['dateNaissance'], auj) : null;

/// La fiche passe-t-elle les axes du patient (lié par [cle], `patientId` d'ordinaire) ? Sans axe posé : toujours.
bool pilPatientRetenu(FichePil r, Map<Object?, FichePil> parPatient, PilAxesPatient a, DateTime auj, {String cle = 'patientId', bool sexeDuPatient = true}) {
  if (!a.actif) return true;
  final p = parPatient[r[cle]];
  if (sexeDuPatient && a.sexe.isNotEmpty && (p == null || p['sexe'] != a.sexe)) return false;
  if (a.age.isNotEmpty) {
    final tr = pilTranchesAgeExamens.firstWhere((x) => x.$1 == a.age);
    final age = pilAgePatient(p, auj);
    if (age == null || age < tr.$3 || age > tr.$4) return false;
  }
  return true;
}

/// Un graphique en barres du nombre de fiches par mois (`AAAA-MM`), sur les [nb] derniers mois portant des fiches.
PilGraphique pilGraphParMois(Iterable<FichePil> rows, String champ, String serie, String titre, {int nb = 12}) {
  final parMois = <String, int>{};
  for (final r in rows) {
    final m = pilMois(r[champ]);
    if (m.isNotEmpty) parMois[m] = (parMois[m] ?? 0) + 1;
  }
  final mois = pilClesTriees(parMois.keys);
  final dernier = mois.length > nb ? mois.sublist(mois.length - nb) : mois;
  return PilGraphique('barres', dernier, [PilSerie(serie, [for (final m in dernier) parMois[m]!])], titre: titre);
}

/// Un graphique en barres du nombre de fiches par tranche d'âge du patient (lié par [cle]) ; les fiches sans âge connu sont comptées à part.
PilGraphique pilGraphParTranche(Iterable<FichePil> rows, Map<Object?, FichePil> parPatient, DateTime auj, String serie, String titre, {String cle = 'patientId'}) {
  final compte = {for (final t in pilTranchesAgeExamens) t.$2: 0};
  var inconnu = 0;
  for (final r in rows) {
    final age = pilAgePatient(parPatient[r[cle]], auj);
    if (age == null) {
      inconnu++;
      continue;
    }
    for (final t in pilTranchesAgeExamens) {
      if (age >= t.$3 && age <= t.$4) {
        compte[t.$2] = compte[t.$2]! + 1;
        break;
      }
    }
  }
  return PilGraphique('barres', [...compte.keys, if (inconnu > 0) 'Âge inconnu'], [PilSerie(serie, [...compte.values, if (inconnu > 0) inconnu])], titre: titre);
}

/// Les lignes à exporter d'une vue : indicateurs, graphiques (une ligne par barre et par série), classements et tableaux — ce que l'écran montre, rien d'autre.
List<Map<String, Object?>> pilLignesVue(PilVue v) {
  final l = <Map<String, Object?>>[];
  for (final k in v.kpis) {
    l.add({'rubrique': 'Indicateur', 'libelle': k.libelle, 'serie': '', 'valeur': k.valeur});
  }
  for (final g in v.graphiques) {
    for (final s in g.series) {
      for (var i = 0; i < g.etiquettes.length && i < s.donnees.length; i++) {
        l.add({'rubrique': g.titre ?? 'Graphique', 'libelle': g.etiquettes[i], 'serie': s.libelle, 'valeur': nombre(s.donnees[i])});
      }
    }
  }
  for (final c in v.classements) {
    for (final it in c.items) {
      l.add({'rubrique': 'Classement', 'libelle': it.$1, 'serie': '', 'valeur': nombre(it.$2)});
    }
  }
  for (final t in v.tables) {
    for (final r in t.lignes) {
      l.add({'rubrique': t.titre ?? 'Tableau', 'libelle': r.isNotEmpty ? r.first : '', 'serie': r.length > 1 ? t.entetes[1] : '', 'valeur': r.skip(1).join(' · ')});
    }
  }
  return l;
}

/// « Exporter les indicateurs » : le bouton qui ouvre la fenêtre d'export commune (droit d'exporter, CSV ou Excel, journal) sur les lignes de la vue affichée.
Widget pilBoutonExportVue(BuildContext context, {required String nom, required String titre, required PilVue Function() vue}) => BoutonSigh(
    key: Key('pil:exporter:$nom'),
    libelle: 'Exporter les indicateurs',
    icone: LucideIcons.download,
    variante: VarianteBouton.secondaire,
    onPressed: () {
      final lignes = pilLignesVue(vue());
      ouvrirExport(
          context,
          SourceExport(
            nom: nom,
            titre: titre,
            colonnes: () => const [
              ColonneTableau(cle: 'rubrique', libelle: 'Rubrique'),
              ColonneTableau(cle: 'libelle', libelle: 'Libellé'),
              ColonneTableau(cle: 'serie', libelle: 'Série'),
              ColonneTableau(cle: 'valeur', libelle: 'Valeur', droite: true),
            ],
            lignes: (_) => lignes,
            nbSelection: 0,
            nbFiltre: lignes.length,
            nbTout: lignes.length,
            filtreActif: false,
          ));
    });
