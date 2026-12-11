import 'package:flutter/material.dart';
import 'package:sigh_domaine/sigh_domaine.dart';

import '../../donnees/magasin.dart';
import '../../impression/piece.dart';
import '../m4/mat_commun.dart' show matImprimer;

/// LA DESCRIPTION DE POSTE IMPRIMÉE (Direction, 29/11/2026) : la mise en page des deux descriptions remises. En-tête de la clinique, « DESCRIPTION DE POSTE », puis quatre parties dans des tableaux bordés :
/// I identification du poste, II missions, activités et tâches (une colonne « Missions » qui couvre les activités de la mission, une colonne de résultats attendus et d'indicateurs), III relations
/// fonctionnelles (plan interne et plan externe : entités et moyens de contact) et environnement de travail, IV compétences et qualifications requises. Aucun mot n'est écrit pour la clinique : tout vient de la fiche.

PartForm _x(String t, {bool gras = false, bool italique = false}) => TxtForm(t, gras: gras, italique: italique);

CelluleForm _libelle(String t, {int flex = 1, bool centre = true}) => CelluleForm([
      [_x(t, gras: true)]
    ], flex: flex, centre: centre);

/// Une cellule : un libellé en gras puis ses valeurs, une par ligne.
CelluleForm _rubrique(String libelle, List<String> lignes, {int flex = 1, String prefixe = ''}) => CelluleForm([
      [_x(libelle, gras: true)],
      for (final l in lignes)
        [_x('$prefixe$l')]
    ], flex: flex);

/// Une cellule de liste : « - ligne » par ligne ; vide, une ligne blanche (la cellule garde sa hauteur).
CelluleForm _liste(List<String> lignes, {int flex = 1, String tiret = '- '}) => CelluleForm(
    lignes.isEmpty
        ? [
            [_x(' ')]
          ]
        : [
            for (final l in lignes)
              [_x('$tiret$l')]
          ],
    flex: flex);

String _t(Object? v, [String vide = '']) => v == null || '$v'.trim().isEmpty ? vide : '$v'.trim();

/// Les blocs de la description : quatre tableaux (un par partie), prêts pour [PieceA4].
List<BlocPiece> blocsDescriptionDePoste(Fiche r) {
  final missions = fpMissionsNumerotees(r);
  final rel = fpRelations(r);

  // I — Identification du poste.
  final identification = BlocFormulaire([
    RangeeForm([_libelle('I-   IDENTIFICATION DU POSTE', centre: false)]),
    RangeeForm([_libelle('ÉLABORATION', flex: 2), _libelle('MISE À JOUR', flex: 2), _libelle('INTITULÉ DU POSTE', flex: 7), _libelle('NUMÉRO D’ARCHIVAGE', flex: 3)]),
    RangeeForm([
      CelluleForm([
        [_x(rhaVrai(r['elaboration']) ? rhaDateFR(r['elaboration']) : '—')]
      ], flex: 2, centre: true),
      CelluleForm([
        [_x(rhaVrai(r['miseAJour']) ? rhaDateFR(r['miseAJour']) : '-')]
      ], flex: 2, centre: true),
      CelluleForm([
        [_x(_t(r['intitule']).toUpperCase(), gras: true)]
      ], flex: 7, centre: true, taille: 11),
      CelluleForm([
        [_x(_t(r['archivage'], '—'))]
      ], flex: 3, centre: true),
    ]),
    RangeeForm([
      _rubrique('STRUCTURE DE RATTACHEMENT', [_t(r['rattachement'], '—')], flex: 4),
      CelluleForm([
        [_x('NIVEAU HIÉRARCHIQUE', gras: true)],
        [_x('N : ', gras: true), _x(_t(r['niveauN'], '—'))],
        [_x('N+1 : ', gras: true), _x(_t(r['niveauSup'], '—'))],
        [_x('N−1 : ', gras: true), _x(_t(r['niveauInf'], '—'))],
      ], flex: 6),
      _rubrique('STATUT DU TITULAIRE', [_t(fpStatutTitulaire(r), '—')], flex: 3),
    ]),
    RangeeForm([_libelle('TEXTES RÉGLEMENTAIRES LIÉS AU POSTE', flex: 3, centre: false), _liste(fpLignes(r['textes']), flex: 9)]),
    RangeeForm([
      _libelle('Résumé succinct du poste', flex: 3, centre: false),
      CelluleForm([
        [_x(_t(r['resume'], '—'))]
      ], flex: 9),
    ]),
  ]);

  // II — Missions, activités et tâches : la colonne des missions couvre les activités, celle des résultats aussi.
  final partieMissions = BlocFormulaire([
    RangeeForm([_libelle('II-   MISSIONS, ACTIVITÉS ET TÂCHES', centre: false)]),
    RangeeForm([_libelle('MISSIONS', flex: 4), _libelle('ACTIVITÉS ET TÂCHES', flex: 8), _libelle('RÉSULTATS ATTENDUS ET INDICATEURS DE PERFORMANCES', flex: 5, centre: false)]),
    if (missions.isEmpty)
      RangeeForm([
        CelluleForm([
          [_x('Aucune mission n’est encore décrite pour ce poste.', italique: true)]
        ])
      ])
    else
      for (final m in missions)
        GroupeForm(
          [
            if (m.activites.isEmpty)
              RangeeForm([
                CelluleForm([
                  [_x(' ')]
                ])
              ])
            else
              for (final (n, a) in m.activites)
                RangeeForm([
                  CelluleForm([
                    [_x('Activité $n : ', gras: true), _x(a)]
                  ])
                ]),
          ],
          _liste(m.resultats),
          flexGauche: 8,
          flexDroite: 5,
          flexAvant: 4,
          avant: CelluleForm([
            [_x('Mission ${m.rang} : ', gras: true), _x(m.libelle, gras: true)]
          ]),
        ),
  ]);

  // III — Relations fonctionnelles et environnement de travail.
  final relations = BlocFormulaire([
    RangeeForm([_libelle('III-   RELATIONS FONCTIONNELLES ET ENVIRONNEMENT DE TRAVAIL', centre: false)]),
    RangeeForm([_libelle('1-   RELATIONS FONCTIONNELLES', centre: false)]),
    RangeeForm([_libelle('AU PLAN INTERNE'), _libelle('AU PLAN EXTERNE')]),
    RangeeForm([
      CelluleForm([
        [_x('POSTE ET ENTITÉS', italique: true)]
      ], centre: true),
      CelluleForm([
        [_x('MOYENS DE CONTACT', italique: true)]
      ], centre: true),
      CelluleForm([
        [_x('ENTITÉS', italique: true)]
      ], centre: true),
      CelluleForm([
        [_x('MOYENS DE CONTACT', italique: true)]
      ], centre: true),
    ]),
    RangeeForm([_liste(rel.interneEntites), _liste(rel.interneMoyens), _liste(rel.externeEntites), _liste(rel.externeMoyens)]),
    RangeeForm([_libelle('2-   ENVIRONNEMENT ET MOYENS DE TRAVAIL', centre: false)]),
    RangeeForm([
      _liste(rel.lieux, flex: 2),
      CelluleForm([
        [_x(rel.moyensDeTravail.isEmpty ? ' ' : rel.moyensDeTravail.join(', '))]
      ], flex: 8),
    ]),
  ]);

  // IV — Compétences et qualifications requises.
  final competences = BlocFormulaire([
    RangeeForm([_libelle('IV-   COMPÉTENCES ET QUALIFICATIONS REQUISES', centre: false)]),
    RangeeForm([_libelle('DIPLÔMES ATTENDUS', flex: 3), _libelle('COMPÉTENCES TECHNIQUES (SAVOIR-FAIRE)', flex: 6), _libelle('SAVOIR-ÊTRE', flex: 4)]),
    RangeeForm([_liste(fpLignes(r['diplomes']), flex: 3), _liste(fpLignes(r['savoirFaire']), flex: 6), _liste(fpLignes(r['savoirEtre']), flex: 4)]),
  ]);

  return [identification, const BlocTexte(' '), partieMissions, const BlocTexte(' '), relations, const BlocTexte(' '), competences];
}

/// Ouvre l'aperçu de la description de poste (impression papier et PDF).
void imprimerDescriptionDePoste(BuildContext ctx, Fiche r) => matImprimer(ctx, titre: 'DESCRIPTION DE POSTE', blocs: blocsDescriptionDePoste(r), lieuDate: false);
