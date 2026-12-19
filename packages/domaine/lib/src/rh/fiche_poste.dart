import 'rha_regles.dart';

/// LA DESCRIPTION DE POSTE (Direction, 29/11/2026 : « elle doit suivre » les deux descriptions remises, à la création, à l'édition et à l'impression). Quatre parties, dans l'ordre du document :
/// I identification du poste (élaboration, mise à jour, intitulé, numéro d'archivage ; structure de rattachement, niveau hiérarchique N, N+1, N−1, statut du titulaire ; textes réglementaires ;
/// résumé succinct), II missions, activités et tâches avec leurs résultats attendus et indicateurs de performance, III relations fonctionnelles (au plan interne et externe : entités et moyens de
/// contact) et environnement de travail (lieux, moyens), IV compétences et qualifications (diplômes, savoir-faire, savoir-être).
///
/// Règles pures, sans écran : le formulaire, l'aperçu, l'impression et l'amorçage des fiches des postes de l'organigramme les lisent.

/// Le plus grand nombre de missions que le formulaire de saisie propose.
const int fpMissionsMax = 10;

/// Les lignes d'un champ multiligne : une par ligne non vide, sans le tiret de liste (« - Convention collective » devient « Convention collective »). Une liste déjà faite est reprise telle quelle.
List<String> fpLignes(Object? v) {
  if (v == null) return const [];
  final brut = v is List ? [for (final x in v) '$x'] : '$v'.split(RegExp(r'\r?\n'));
  return [
    for (final l in brut)
      if (l.replaceFirst(RegExp(r'^\s*[-–•]\s*'), '').trim().isNotEmpty) l.replaceFirst(RegExp(r'^\s*[-–•]\s*'), '').trim()
  ];
}

/// Une mission mise en forme pour l'affichage et l'impression : son libellé, ses activités NUMÉROTÉES EN CONTINU d'une mission à l'autre (« Activité 8 » commence la mission suivante, comme au document),
/// ses résultats attendus et indicateurs de performance.
typedef FpMission = ({int rang, String libelle, List<(int, String)> activites, List<String> resultats});

List<FpMission> fpMissionsNumerotees(RhaFiche f) {
  var n = 0;
  final sortie = <FpMission>[];
  var rang = 0;
  for (final m in rhaMissionsDeFiche(f)) {
    rang++;
    final activites = [
      for (final a in fpLignes(m['activites'])) (++n, a),
    ];
    sortie.add((rang: rang, libelle: '${m['mission'] ?? ''}'.trim(), activites: activites, resultats: fpLignes(m['indicateurs'] ?? m['resultats'])));
  }
  return sortie;
}

/// Les relations et l'environnement lus de la fiche, avec le repli sur les champs d'AVANT la description structurée (`relationsInternes`, `relationsExternes`, `environnement` : un texte seul).
typedef FpRelations = ({List<String> interneEntites, List<String> interneMoyens, List<String> externeEntites, List<String> externeMoyens, List<String> lieux, List<String> moyensDeTravail});

FpRelations fpRelations(RhaFiche f) => (
      interneEntites: fpLignes(rhaVrai(f['relationsInternesEntites']) ? f['relationsInternesEntites'] : f['relationsInternes']),
      interneMoyens: fpLignes(f['relationsInternesMoyens']),
      externeEntites: fpLignes(rhaVrai(f['relationsExternesEntites']) ? f['relationsExternesEntites'] : f['relationsExternes']),
      externeMoyens: fpLignes(f['relationsExternesMoyens']),
      lieux: fpLignes(f['environnementLieux']),
      moyensDeTravail: fpLignes(rhaVrai(f['environnementMoyens']) ? f['environnementMoyens'] : f['environnement']),
    );

/// Le statut du TITULAIRE du poste (« Employé ») : champ `statutTitulaire`. Les fiches d'avant le rangeaient dans `statut`, qui dit aussi si la fiche est active ou archivée : cette valeur n'est reprise que si
/// ce n'est pas un état de fiche.
String fpStatutTitulaire(RhaFiche f) {
  if (rhaVrai(f['statutTitulaire'])) return '${f['statutTitulaire']}'.trim();
  final ancien = '${f['statut'] ?? ''}'.trim();
  return const {'', 'actif', 'archive', 'supprime'}.contains(ancien.toLowerCase()) ? '' : ancien;
}

/// Le texte d'attente d'une rubrique que la Direction n'a pas encore renseignée : dit, jamais inventé.
const String fpACompleter = 'À compléter par la Direction';

/// La fiche d'un POSTE de l'organigramme : l'intitulé du poste, son niveau dans l'organigramme (un fait), le reste « à compléter par la Direction » (la hiérarchie, le rattachement, les missions
/// n'ont pas été remis : rien n'est inventé). `posteId` la relie au poste. Elle est « à rédiger » jusqu'à ce que la Direction y écrive.
RhaFiche fpFicheDuPoste(RhaFiche poste) => {
      'intitule': '${poste['poste'] ?? ''}'.trim(),
      'posteId': poste['id'],
      'rattachement': fpACompleter,
      'niveauN': poste['niveau'] == null ? '' : 'Niveau ${poste['niveau']} de l’organigramme',
      'niveauSup': '',
      'niveauInf': '',
      'statutTitulaire': '',
      'resume': 'Missions à compléter par la Direction.',
      'missions': <Object?>[],
      'missionsAcompleter': true,
      'redigee': false,
      'source': 'Poste de l’organigramme : fiche créée avec le poste, contenu à compléter par la Direction',
    };

String _cle(Object? s) => '$s'.trim().toLowerCase();

/// Les postes de l'organigramme (actifs) qui n'ont pas encore de fiche de poste : une fiche (active ou archivée) les désigne par `posteId`, ou à défaut par le même intitulé.
List<RhaFiche> fpPostesSansFiche(List<RhaFiche> postes, List<RhaFiche> fiches) {
  final ids = {for (final f in fiches) if (rhaVrai(f['posteId'])) '${f['posteId']}'};
  final intitules = {for (final f in fiches) _cle(f['intitule'])};
  return [
    for (final p in postes)
      if ('${p['statut']}' != 'archive' && '${p['poste'] ?? ''}'.trim().isNotEmpty && !ids.contains('${p['id']}') && !intitules.contains(_cle(p['poste']))) p
  ];
}
