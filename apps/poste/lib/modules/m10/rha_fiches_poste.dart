import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sigh_domaine/sigh_domaine.dart';

import '../../core/jetons_shell.dart';
import '../../donnees/magasin.dart';
import '../../kit/kit.dart';
import '../../shell/contexte_ecran.dart';
import '../m13/adm_commun.dart';
import 'fiche_poste_imprimee.dart';
import 'rha_commun.dart';
import 'rhf_dossier.dart' show rhfCopieFichePoste, rhfFiltresFichesPoste, rhfOptionsProfils, rhfResumeProfil;

/// `m10-fiches-poste` — description de poste : identification, missions et INDICATEURS CHIFFRÉS (ce sont eux qui rendent l'évaluation NS 131
/// mesurable), relations fonctionnelles, compétences. La création, l'édition et l'impression SUIVENT les descriptions de poste de l'établissement (Direction, 29/11/2026) : quatre parties,
/// des missions avec leurs activités et leurs résultats attendus, des relations au plan interne et externe, des compétences. Chaque poste de l'organigramme a sa fiche ; celles dont le contenu n'a pas
/// été remis restent marquées « à rédiger » — jamais inventées.
class EcranFichesPoste extends StatelessWidget with EcranMaquette {
  const EcranFichesPoste({super.key});
  @override
  String get titre => 'Fiches de poste';
  @override
  String get description => 'Identification, missions, indicateurs de performance, relations fonctionnelles et compétences requises.';
  @override
  String? get regle =>
      'Le gabarit suit les descriptions de poste de l’établissement. Les indicateurs chiffrés en sont le cœur : ce sont eux qui rendent l’évaluation mesurable. Un poste dont le document n’a pas été remis reçoit une fiche vide, marquée « à rédiger » — les inventer donnerait à l’établissement des missions qu’il n’a jamais écrites.';

  static const String _aideLignes = 'Une ligne par élément.';

  /// Les champs de la fiche, dans l'ordre du document. Les missions sont saisies par blocs : le nombre de missions choisi fait apparaître autant de blocs (intitulé, activités, résultats attendus).
  static List<ChampDef> _champs({int maxMissions = fpMissionsMax, List<OptionChamp> profils = const []}) {
    final max = maxMissions < fpMissionsMax ? fpMissionsMax : maxMissions;
    return [
      const ChampDef.section('I — Identification du poste'),
      const ChampDef(nom: 'intitule', libelle: 'Intitulé du poste', requis: true),
      const ChampDef(nom: 'archivage', libelle: 'Numéro d’archivage'),
      const ChampDef(nom: 'elaboration', libelle: 'Date d’élaboration', type: TypeChamp.date),
      const ChampDef(nom: 'miseAJour', libelle: 'Date de mise à jour', type: TypeChamp.date),
      const ChampDef(nom: 'rattachement', libelle: 'Structure de rattachement', requis: true),
      const ChampDef(nom: 'niveauN', libelle: 'Niveau hiérarchique — N'),
      const ChampDef(nom: 'niveauSup', libelle: 'Niveau hiérarchique — N+1'),
      const ChampDef(nom: 'niveauInf', libelle: 'Niveau hiérarchique — N−1'),
      const ChampDef(nom: 'statutTitulaire', libelle: 'Statut du titulaire'),
      // LE PROFIL DE DROITS du poste (Direction, 06/12/2026) : un rôle LU de la matrice en vigueur, jamais saisi en texte libre.
      ChampDef(
          nom: 'profilRbac',
          libelle: 'Profil de droits (matrice)',
          type: TypeChamp.select,
          sansPreselection: true,
          options: profils,
          aide: 'Le rôle de la matrice des droits que reçoit le titulaire du poste ; il se règle à la fiche de rôle, pas ici.'),
      const ChampDef(nom: 'textes', libelle: 'Textes réglementaires liés au poste', type: TypeChamp.textarea, lignes: 3, col: ColChamp.plein, aide: _aideLignes),
      const ChampDef(nom: 'resume', libelle: 'Résumé succinct du poste', type: TypeChamp.texteRiche, stockageTexte: true, lignes: 2, requis: true, col: ColChamp.plein),
      const ChampDef.section('II — Missions, activités et tâches'),
      ChampDef(
          nom: 'nbMissions',
          libelle: 'Nombre de missions',
          type: TypeChamp.select,
          options: [for (var i = 0; i <= max; i++) OptionChamp('$i', i == 0 ? 'Aucune mission décrite' : '$i')],
          aide: 'Chaque mission a ses activités et ses résultats attendus, un par ligne. Les activités sont numérotées en continu d’une mission à l’autre.'),
      for (var k = 1; k <= max; k++) ...[
        ChampDef(
            nom: 'm${k}_libelle',
            libelle: 'Mission $k — intitulé',
            col: ColChamp.plein,
            condition: (controle: 'nbMissions', quand: [for (var i = k; i <= max; i++) '$i'])),
        ChampDef(
            nom: 'm${k}_activites',
            libelle: 'Mission $k — activités et tâches',
            type: TypeChamp.textarea,
            lignes: 4,
            col: ColChamp.plein,
            aide: _aideLignes,
            condition: (controle: 'nbMissions', quand: [for (var i = k; i <= max; i++) '$i'])),
        ChampDef(
            nom: 'm${k}_resultats',
            libelle: 'Mission $k — résultats attendus et indicateurs de performance',
            type: TypeChamp.textarea,
            lignes: 3,
            col: ColChamp.plein,
            aide: _aideLignes,
            condition: (controle: 'nbMissions', quand: [for (var i = k; i <= max; i++) '$i'])),
      ],
      const ChampDef.section('III — Relations fonctionnelles et environnement de travail'),
      const ChampDef(nom: 'relationsInternesEntites', libelle: 'Au plan interne — poste et entités', type: TypeChamp.textarea, lignes: 3, aide: _aideLignes),
      const ChampDef(nom: 'relationsInternesMoyens', libelle: 'Au plan interne — moyens de contact', type: TypeChamp.textarea, lignes: 3, aide: _aideLignes),
      const ChampDef(nom: 'relationsExternesEntites', libelle: 'Au plan externe — entités', type: TypeChamp.textarea, lignes: 3, aide: _aideLignes),
      const ChampDef(nom: 'relationsExternesMoyens', libelle: 'Au plan externe — moyens de contact', type: TypeChamp.textarea, lignes: 3, aide: _aideLignes),
      const ChampDef(nom: 'environnementLieux', libelle: 'Environnement de travail — lieux', type: TypeChamp.textarea, lignes: 2, aide: _aideLignes),
      const ChampDef(nom: 'environnementMoyens', libelle: 'Moyens de travail', type: TypeChamp.textarea, lignes: 2, aide: _aideLignes),
      const ChampDef.section('IV — Compétences et qualifications requises'),
      const ChampDef(nom: 'diplomes', libelle: 'Diplômes attendus', type: TypeChamp.textarea, lignes: 3, aide: _aideLignes),
      const ChampDef(nom: 'savoirFaire', libelle: 'Compétences techniques (savoir-faire)', type: TypeChamp.textarea, lignes: 4, aide: _aideLignes),
      const ChampDef(nom: 'savoirEtre', libelle: 'Savoir-être', type: TypeChamp.textarea, lignes: 4, aide: _aideLignes),
    ];
  }

  static String _texte(Iterable<String> lignes) => lignes.join('\n');

  /// Les valeurs de départ du formulaire d'une fiche existante : ses champs, les missions déployées en blocs, les relations lues avec le repli sur les champs d'avant.
  static Fiche _pourEdition(Fiche r) {
    final missions = rhaMissionsDeFiche(r);
    final rel = fpRelations(r);
    return {
      ...r,
      'statutTitulaire': fpStatutTitulaire(r),
      'nbMissions': '${missions.length}',
      for (final (i, m) in missions.indexed) ...{
        'm${i + 1}_libelle': '${m['mission'] ?? ''}',
        'm${i + 1}_activites': _texte(fpLignes(m['activites'])),
        'm${i + 1}_resultats': _texte(fpLignes(m['indicateurs'] ?? m['resultats'])),
      },
      'textes': _texte(fpLignes(r['textes'])),
      'relationsInternesEntites': _texte(rel.interneEntites),
      'relationsInternesMoyens': _texte(rel.interneMoyens),
      'relationsExternesEntites': _texte(rel.externeEntites),
      'relationsExternesMoyens': _texte(rel.externeMoyens),
      'environnementLieux': _texte(rel.lieux),
      'environnementMoyens': _texte(rel.moyensDeTravail),
      'diplomes': _texte(fpLignes(r['diplomes'])),
      'savoirFaire': _texte(fpLignes(r['savoirFaire'])),
      'savoirEtre': _texte(fpLignes(r['savoirEtre'])),
    };
  }

  /// La fiche enregistrée d'après la saisie : les blocs de missions deviennent la liste `missions` (intitulé, activités, indicateurs), les champs d'aide à la saisie ne sont pas gardés.
  static Fiche _depuisSaisie(Map<String, Object?> v) {
    final nb = int.tryParse('${v['nbMissions'] ?? 0}') ?? 0;
    final missions = [
      for (var k = 1; k <= nb; k++)
        <String, Object?>{
          'mission': '${v['m${k}_libelle'] ?? ''}'.trim(),
          'activites': fpLignes(v['m${k}_activites']),
          'indicateurs': fpLignes(v['m${k}_resultats']),
        }
    ];
    final propre = {...v}..removeWhere((k, _) => k == 'nbMissions' || RegExp(r'^m\d+_').hasMatch(k));
    return {...propre, 'missions': missions, 'missionsAcompleter': missions.isEmpty};
  }

  void _saisir(BuildContext context, CollectionMagasin col, {Fiche? existante}) {
    final n = existante == null ? 0 : rhaMissionsDeFiche(existante).length;
    admSaisir(context,
        col: col,
        champs: _champs(maxMissions: n, profils: rhfOptionsProfils(ContexteEcran.of(context))),
        titreCreation: 'Fiche de poste',
        entite: 'Fiche de poste',
        prefixeId: 'FDP',
        taille: TailleModale.lg,
        existante: existante == null ? null : _pourEdition(existante),
        fiche: (v, ex) {
          final f = _depuisSaisie({...v});
          if (ex == null) return rhaFicheDePosteEnregistrable(f);
          // Une fiche existante : seules les valeurs saisies sont écrites ; elle devient « rédigée » dès qu'elle porte des missions.
          return {...f, if ((f['missions'] as List).isNotEmpty) 'redigee': true};
        });
  }

  @override
  Widget build(BuildContext context) {
    final c = ContexteEcran.of(context);
    final col = c.magasin.collection('fichesPoste');
    return ListenableBuilder(
        listenable: col,
        builder: (context, _) {
          final rows = col.actives;
          return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            KpiGrilleSigh(kpis: rhaKpisW(rhaKpisFichesPoste(rows), const [LucideIcons.fileBadge, LucideIcons.checkCheck, LucideIcons.target, LucideIcons.gauge])),
            const SizedBox(height: 16),
            if (rows.isEmpty)
              const NoteSigh(
                  'Aucune fiche de poste n’est enregistrée. Chaque poste de l’organigramme reçoit sa fiche au démarrage du poste ; sinon, créer une fiche avec « Nouvelle fiche de poste ».',
                  icone: LucideIcons.fileQuestionMark)
            else if (rows.any((r) => !rhaVrai(r['redigee'])))
              const NoteSigh(
                'Chaque poste de l’organigramme a sa fiche. Celles dont le contenu n’a pas été remis sont marquées « à rédiger » — les inventer donnerait à l’établissement des missions qu’il n’a jamais écrites, et ces missions serviraient ensuite à évaluer des agents.',
                ton: TonSigh.attention,
                icone: LucideIcons.fileQuestionMark),
            const SizedBox(height: 16),
            TableauSigh(
              colonnes: [
                const ColonneTableau(cle: 'intitule', libelle: 'Intitulé du poste'),
                const ColonneTableau(cle: 'rattachement', libelle: 'Rattachement'),
                ColonneTableau(cle: 'archivage', libelle: 'N° d’archivage', texte: (r) => rhaVrai(r['archivage']) ? '${r['archivage']}' : '—'),
                ColonneTableau(cle: 'missions', libelle: 'Missions', texte: (r) => nombre(rhaMissionsDeFiche(r).length)),
                ColonneTableau(cle: 'profilRbac', libelle: 'Profil de droits', texte: (r) => rhaVrai(r['profilRbac']) ? (c.donnees?.matrice.libelle('${r['profilRbac']}') ?? '${r['profilRbac']}') : '—'),
                ColonneTableau(
                    cle: 'redigee',
                    libelle: 'État',
                    texte: (r) => rhaVrai(r['redigee']) ? 'Validée' : 'À rédiger',
                    rendu: (_, r) => rhaVrai(r['redigee']) ? const BadgeSigh('Validée', ton: TonSigh.succes) : const BadgeSigh('À rédiger', ton: TonSigh.attention)),
              ],
              lignes: trierPar(rows, (r) => r['intitule']),
              messageVide: 'Aucune fiche de poste.',
              nomExport: 'fichesPoste',
              filtres: rhfFiltresFichesPoste(c, rows),
              actions: [
                if (c.droit.editer)
                  BoutonSigh(libelle: 'Nouvelle fiche de poste', icone: LucideIcons.plus, taille: TailleBouton.sm, onPressed: () => _saisir(context, col)),
              ],
              archivage: ArchivageLot(collection: col, droit: c.droit.annuler),
              actionsLigne: (ctx, r) => [
                BoutonIcone(icone: LucideIcons.printer, libelle: 'Imprimer la fiche de poste', onPressed: () => imprimerDescriptionDePoste(context, r)),
                BoutonIcone(
                    icone: LucideIcons.eye,
                    libelle: 'Consulter',
                    onPressed: () => afficherTiroir<void>(context, titre: '${r['intitule']}', largeurMax: 672, corps: _detail(r, profil: rhfResumeProfil(c, r['profilRbac'])))),
                // DUPLIQUER (Direction, 06/12/2026) : la copie repart « à rédiger », sans numéro d'archivage ni dates.
                if (c.droit.editer)
                  BoutonIcone(
                      icone: LucideIcons.copy,
                      libelle: 'Dupliquer la fiche',
                      onPressed: () {
                        final res = col.inserer(rhfCopieFichePoste(r), prefixe: 'FDP');
                        ToastsSigh.afficher(context, 'Fiche dupliquée : « ${res.fiche['intitule']} ».', type: TypeToast.succes, annuler: res.annuler);
                      }),
                ...admActionsLigne(context, c, col, r, modifier: (f) => _saisir(context, col, existante: f)),
              ],
            ),
          ]);
        });
  }

  Widget _section(String titre, Widget child) => Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: CarteSigh(titre: titre, child: child));

  Widget _detail(Fiche r, {String? profil}) {
    String t(Object? v) => rhaVrai(v) ? '$v' : '—';
    String liste(Iterable<String> l) => l.isEmpty ? '—' : l.map((x) => '- $x').join('\n');
    final missions = fpMissionsNumerotees(r);
    final rel = fpRelations(r);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Padding(
          padding: const EdgeInsets.only(bottom: 16),
          child: DescListeSigh([
            ('Intitulé du poste', r['intitule'] as String?),
            ('Numéro d’archivage', t(r['archivage'])),
            ('Élaboration', rhaVrai(r['elaboration']) ? rhaDateFR(r['elaboration']) : '—'),
            ('Mise à jour', rhaVrai(r['miseAJour']) ? rhaDateFR(r['miseAJour']) : '—'),
            ('Structure de rattachement', t(r['rattachement'])),
            ('Niveau N', t(r['niveauN'])),
            ('Niveau N+1', t(r['niveauSup'])),
            ('Niveau N−1', t(r['niveauInf'])),
            ('Statut du titulaire', t(fpStatutTitulaire(r))),
            if (profil != null) ('Profil de droits', profil),
            ('Textes réglementaires', liste(fpLignes(r['textes']))),
            ('Source', t(r['source'])),
          ])),
      if (rhaVrai(r['anomalie'])) Padding(padding: const EdgeInsets.only(bottom: 16), child: NoteSigh('${r['anomalie']}', ton: TonSigh.attention, icone: LucideIcons.triangleAlert)),
      if (rhaVrai(r['resume']))
        _section('Résumé succinct du poste', Text('${r['resume']}', style: const TextStyle(color: JetonsShell.slate600, fontSize: 14, height: 20 / 14))),
      for (final m in missions)
        _section(
            'Mission ${m.rang} — ${m.libelle}',
            Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              MiniTableauSigh(colonnes: [ColonneMini('Activités et tâches', (l) => '${l['a']}')], lignes: [for (final (n, a) in m.activites) {'a': 'Activité $n : $a'}]),
              const SizedBox(height: 12),
              if (m.resultats.isNotEmpty) ...[
                const Text('RÉSULTATS ATTENDUS ET INDICATEURS',
                    style: TextStyle(color: JetonsShell.slate500, fontSize: 12, height: 16 / 12, fontWeight: FontWeight.w600, letterSpacing: 0.6)),
                const SizedBox(height: 4),
                MiniTableauSigh(colonnes: [ColonneMini('Indicateur', (l) => '${l['a']}')], lignes: [for (final a in m.resultats) {'a': a}]),
              ] else
                const Text('Aucun indicateur chiffré au document.', style: TextStyle(color: JetonsShell.slate400, fontSize: 12, height: 16 / 12, fontStyle: FontStyle.italic)),
            ])),
      if (missions.isEmpty)
        const Padding(
            padding: EdgeInsets.only(bottom: 16),
            child: NoteSigh('Cette fiche n’a pas encore été rédigée : le contenu de ce poste n’a pas été remis. Elle se complète avec « Modifier ».', ton: TonSigh.attention, icone: LucideIcons.fileQuestionMark)),
      _section(
          'Relations fonctionnelles et environnement de travail',
          MiniTableauSigh(colonnes: [
            ColonneMini('Rubrique', (l) => '${l['k']}'),
            ColonneMini('Contenu', (l) => '${l['v']}'),
          ], lignes: [
            {'k': 'Au plan interne — poste et entités', 'v': liste(rel.interneEntites)},
            {'k': 'Au plan interne — moyens de contact', 'v': liste(rel.interneMoyens)},
            {'k': 'Au plan externe — entités', 'v': liste(rel.externeEntites)},
            {'k': 'Au plan externe — moyens de contact', 'v': liste(rel.externeMoyens)},
            {'k': 'Environnement — lieux', 'v': liste(rel.lieux)},
            {'k': 'Moyens de travail', 'v': liste(rel.moyensDeTravail)},
          ])),
      _section(
          'Compétences et qualifications requises',
          MiniTableauSigh(colonnes: [
            ColonneMini('Rubrique', (l) => '${l['k']}'),
            ColonneMini('Contenu', (l) => '${l['v']}'),
          ], lignes: [
            {'k': 'Diplômes attendus', 'v': liste(fpLignes(r['diplomes']))},
            {'k': 'Savoir-faire', 'v': liste(fpLignes(r['savoirFaire']))},
            {'k': 'Savoir-être', 'v': liste(fpLignes(r['savoirEtre']))},
          ])),
    ]);
  }
}
