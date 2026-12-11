import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sigh_domaine/sigh_domaine.dart';

import '../../core/jetons_shell.dart';
import '../../impression/piece.dart';
import '../../kit/kit.dart';
import '../../shell/contexte_ecran.dart';
import '../dash/tbb_commun.dart' show ClassementSigh;
import 'rap_commun.dart';

/// `rapports-historique` — « Historique des éditions » : le journal des documents générés, imprimés et exportés, avec l'utilisateur à l'origine de
/// l'édition (RG-12). Écran en LECTURE SEULE : l'historique retrace ce qui a été imprimé, il constitue une preuve et ne peut être retouché — aucune
/// commande d'écriture.
///
/// Les éditions sont celles que le JOURNAL D'AUDIT a retenues, et elles seules (vague 2, Direction, 06/12/2026 : plus aucune ligne de démonstration) :
/// « Archiver » à l'aperçu (impression), « Enregistrer en PDF » (export), avec l'utilisateur, le rôle, l'état, les filtres en force et le format
/// (`admEditionsDuJournal`). Le journal s'exporte en PDF.
class EcranRapHistorique extends StatelessWidget with EcranMaquette {
  const EcranRapHistorique({super.key});

  @override
  String get titre => 'Historique des éditions';

  @override
  String get description =>
      'Journal des documents générés, imprimés et exportés, avec l’utilisateur à l’origine de l’édition.';

  @override
  String get regle =>
      'Écran en lecture seule. L’historique des éditions retrace ce qui a été imprimé : il constitue une preuve et ne peut être retouché.';

  @override
  Widget build(BuildContext context) {
    final c = ContexteEcran.of(context);
    final audit = c.magasin.collection('audit');
    return ListenableBuilder(
        listenable: audit,
        builder: (context, _) {
          final rows = admEditionsDuJournal(audit.toutes);
          final st = rapStatsHistorique(rows, c.aujourdhui);
          final parModule = rapGrouper(rows, 'module');
          final modules = parModule.keys.toList()..sort();
          return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                KpiGrilleSigh(kpis: [
                  KpiSigh(
                      libelle: 'Éditions enregistrées',
                      valeur: nombre(st.editions),
                      icone: LucideIcons.printer,
                      ton: TonSigh.navy),
                  KpiSigh(
                      libelle: 'Ce mois-ci',
                      valeur: nombre(st.ceMois),
                      icone: LucideIcons.calendar,
                      ton: TonSigh.info),
                  KpiSigh(
                      libelle: 'Exports PDF',
                      valeur: nombre(st.pdf),
                      icone: LucideIcons.fileText,
                      ton: TonSigh.succes),
                  KpiSigh(
                      libelle: 'Utilisateurs distincts',
                      valeur: nombre(st.utilisateurs),
                      icone: LucideIcons.users,
                      ton: TonSigh.neutre),
                ]),
                const SizedBox(height: 16),
                const NoteSigh(
                    'Chaque édition est journalisée avec son identifiant unique de document, l’utilisateur générateur et l’horodatage, conformément à l’exigence de traçabilité.'),
                const SizedBox(height: 16),
                TableauSigh(
                  titre: 'Journal des éditions',
                  lignes: rows,
                  taillePage: 20,
                  nomExport: 'historique-editions',
                  messageVide: 'Aucune édition au journal : chaque PDF enregistré ou pièce archivée depuis un aperçu s’y inscrit.',
                  actions: [
                    BoutonSigh(
                        libelle: 'Exporter le journal (PDF)',
                        icone: LucideIcons.fileDown,
                        taille: TailleBouton.sm,
                        onPressed: () => rapApercu(
                            context,
                            PieceA4(
                              titre: 'Journal des éditions',
                              sousTitre: 'Au ${dateFR(c.aujourdhui)}',
                              reference: rapReference(c),
                              utilisateur: acteur(c).nom,
                              edite: c.aujourdhui,
                              cartouche: [('Éditions', nombre(rows.length)), ('Utilisateurs distincts', nombre(st.utilisateurs))],
                              tableaux: [
                                TableauEtat(colonnes: [
                                  ColonneEtat(libelle: 'Date et heure', valeur: (r) {
                                    final d = rapDateHeure(r['dateHeure']);
                                    return d == null ? '' : dateHeure(d);
                                  }),
                                  ColonneEtat(libelle: 'Utilisateur', valeur: (r) => r['utilisateur']),
                                  ColonneEtat(libelle: 'Rôle', valeur: (r) => r['role']),
                                  ColonneEtat(libelle: 'État', valeur: (r) => r['etat']),
                                  ColonneEtat(libelle: 'Filtres', valeur: (r) => r['filtres']),
                                  ColonneEtat(libelle: 'Action', valeur: (r) => r['action']),
                                  ColonneEtat(libelle: 'Format', valeur: (r) => r['format']),
                                ], lignes: rows),
                              ],
                              signatures: const [Signature('La Direction', qualite: PaiQualite.daf)],
                            ))),
                  ],
                  filtres: [
                    FiltreTableau(
                        nom: 'format',
                        libelle: 'Format',
                        options: [for (final f in rapFormats) OptionChamp(f)]),
                    FiltreTableau(
                        nom: 'module',
                        libelle: 'Module',
                        options: [for (final m in modules) OptionChamp(m)]),
                  ],
                  colonnes: [
                    ColonneTableau(
                        cle: 'reference',
                        libelle: 'Réf. document',
                        sansCoupure: true,
                        rendu: (_, r) =>
                            Text('${r['reference']}', style: rapMono)),
                    ColonneTableau(
                        cle: 'dateHeure',
                        libelle: 'Horodatage',
                        sansCoupure: true,
                        valeur: (r) => rapMs(r['dateHeure']) ?? 0,
                        texte: (r) {
                          final d = rapDateHeure(r['dateHeure']);
                          return d == null ? '' : dateHeure(d);
                        }),
                    const ColonneTableau(cle: 'etat', libelle: 'État édité'),
                    const ColonneTableau(cle: 'action', libelle: 'Action'),
                    const ColonneTableau(cle: 'role', libelle: 'Rôle'),
                    const ColonneTableau(cle: 'filtres', libelle: 'Filtres'),
                    ColonneTableau(
                        cle: 'module',
                        libelle: 'Module',
                        rendu: (_, r) =>
                            BadgeSigh('${r['module']}', ton: TonSigh.navy)),
                    ColonneTableau(
                        cle: 'format',
                        libelle: 'Format',
                        rendu: (_, r) => BadgeSigh('${r['format']}')),
                    const ColonneTableau(
                        cle: 'utilisateur', libelle: 'Généré par'),
                    ColonneTableau(
                        cle: 'poste',
                        libelle: 'Poste',
                        sansCoupure: true,
                        rendu: (_, r) => Text('${r['poste']}',
                            style:
                                rapMono.copyWith(color: JetonsShell.slate500))),
                  ],
                ),
                const SizedBox(height: 16),
                rapDeux(
                  CarteSigh(
                      titre: 'Éditions par module',
                      child: GraphiqueBarres(
                          etiquettes: parModule.keys.toList(),
                          series: [
                            SerieGraphique('Éditions',
                                [for (final l in parModule.values) l.length])
                          ])),
                  CarteSigh(
                      titre: 'États les plus édités',
                      child: ClassementSigh(rapEtatsLesPlusEdites(rows))),
                ),
              ]);
        });
  }
}
