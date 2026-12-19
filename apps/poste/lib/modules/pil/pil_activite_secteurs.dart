import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sigh_domaine/sigh_domaine.dart';

import '../../core/jetons_shell.dart';
import '../../core/service_parametres.dart' show serviceParametres;
import '../../impression/piece.dart' show Signature;
import '../../kit/kit.dart';
import '../../shell/contexte_ecran.dart';
import 'filtres_tableau_bord.dart';

/// `pil-activite-secteurs` — « Rapport d'activité par secteur » (décision de l'utilisateur du 11/12/2026) : ruban Pilotage, méga-menu « Pilotage & analyse », droits de
/// l'écran « Direction » (écran ajouté, `DonneesNavigation.ecransAjoutes`). LECTURE SEULE. Le calcul est au domaine (`actRapportSecteurs`) : l'écran lit les deux réglages
/// datés (secteurs, rattachement des actes), le catalogue des prestations et tarifs, les pièces et le registre des consultations, puis AFFICHE ce que le domaine rend. Aucun
/// patient n'est nommé : des nombres d'actes et, pour la pharmacie, un montant. Un comptage impossible s'écrit « non calculable », jamais zéro ; un acte du catalogue que rien
/// ne rattache est signalé. Période : le mois en cours à l'ouverture, filtre de dates libre ; « Exporter » (Excel) et « Imprimer » (A4, en-tête des paramètres, signature de
/// la Direction, PDF par l'aperçu) sont ceux des tableaux de bord.
class EcranActiviteSecteurs extends StatelessWidget with EcranMaquette {
  const EcranActiviteSecteurs({super.key});

  @override
  String get titre => 'Rapport d’activité par secteur';

  @override
  String get description => 'Les actes facturés de chaque secteur sur la période (une ligne par acte, un total par secteur), le nombre total des consultations et les recettes de la pharmacie.';

  static String _reglage(ContexteEcran c, String cle) =>
      '${serviceParametres(c.magasin, auteur: () => 'lecture').valeur(cle, parametreDateIso(c.aujourdhui)) ?? definitionDeParametre(cle)?.defaut ?? ''}';

  @override
  Widget build(BuildContext context) {
    final c = ContexteEcran.of(context);
    final m = c.magasin;
    return KeyedSubtree(
        key: const Key('actsec:filtres'),
        child: FiltresTableauBord(
            nom: 'activite-secteurs',
            titre: 'Rapport d’activité par secteur',
            periodeInitiale: 'mois',
            // « La Direction » : jamais « DAF » ; le nom du titulaire est lu au personnel et s'imprime sous la ligne.
            signatures: const [Signature('La Direction', qualite: PaiQualite.direction)],
            ecoute: Listenable.merge([for (final x in ['factures', 'tarifs', 'consultations', 'parametres']) m.collection(x)]),
            construire: (context, fl, sortie) {
              // Sans borne posée (« Toute la période ») : la borne vide est ouverte (règle du domaine).
              final du = fl.du, au = fl.au;
              final r = actRapportSecteurs(
                secteursTexte: _reglage(c, actCleSecteurs),
                rattachementsTexte: _reglage(c, actCleRattachements),
                catalogue: m.collection('tarifs').toutes,
                factures: m.collection('factures').toutes,
                consultations: m.collection('consultations').toutes,
                du: du,
                au: au,
              );
              if (!r.ok) {
                return NoteSigh('${r.refus!.motif} ${r.refus!.geste}', key: const Key('actsec:refus'), ton: TonSigh.danger, icone: LucideIcons.circleAlert);
              }
              String val(num? v, String mode) => actValeurAffichee(v, mode, money, nombre);
              for (final s in r.secteurs) {
                for (final l in s.lignes) {
                  sortie.ligne(s.secteur.libelle, l.libelle, val(l.valeur, s.secteur.mode));
                }
                sortie.ligne(s.secteur.libelle, 'Total du secteur', s.total == null ? '$actNonCalculable (${s.motif})' : val(s.total, s.secteur.mode));
              }
              for (final n in r.nonRattaches) {
                sortie.ligne('Actes non rattachés', '${n.libelle} (${n.code})', nombre(n.nombre));
              }
              for (final n in r.horsRattachement) {
                sortie.ligne('Lignes facturées hors rattachement', n.libelle, nombre(n.nombre));
              }
              for (final x in r.remarques) {
                sortie.ligne('Remarque', x, '');
              }
              return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                KpiGrilleSigh(
                    kpis: [
                  for (final s in r.secteurs)
                    KpiSigh(
                        libelle: s.secteur.libelle,
                        valeur: val(s.total, s.secteur.mode),
                        indice: s.total == null ? s.motif : (s.secteur.mode == actModeRecettes ? 'montant facturé' : (s.secteur.mode == actModeConsultations ? 'consultations' : 'actes facturés')),
                        icone: s.secteur.mode == actModeRecettes ? LucideIcons.pill : LucideIcons.activity,
                        ton: s.total == null ? TonSigh.attention : TonSigh.info),
                ]),
                const SizedBox(height: 8),
                const Text(
                    'Compte les actes FACTURÉS de la période (pièces émises ; ni pro-forma, ni pièce archivée ou annulée). Le rattachement des actes aux secteurs est un réglage daté '
                    '(Paramètres › Listes de référence — Rapports), proposition à valider par la Direction.',
                    key: Key('actsec:a-valider'),
                    style: TextStyle(color: JetonsShell.slate500, fontSize: 11)),
                for (final s in r.secteurs) ...[
                  const SizedBox(height: 16),
                  TableauSigh(
                    key: Key('actsec:secteur:${s.secteur.code}'),
                    titre: '${s.secteur.libelle} — total : ${s.total == null ? '$actNonCalculable (${s.motif})' : val(s.total, s.secteur.mode)}',
                    nomExport: 'activite-secteur-${s.secteur.code}',
                    proposerImport: false,
                    recherche: false,
                    messageVide: 'Aucun acte rattaché à ce secteur : à rattacher par le réglage.',
                    colonnes: [
                      const ColonneTableau(cle: 'libelle', libelle: 'Acte'),
                      const ColonneTableau(cle: 'actes', libelle: 'Acte(s) du catalogue'),
                      ColonneTableau(cle: 'valeur', libelle: s.secteur.mode == actModeRecettes ? 'Montant' : 'Nombre', droite: true),
                    ],
                    lignes: [
                      for (final (i, l) in s.lignes.indexed)
                        <String, Object?>{
                          'id': '$i',
                          'libelle': l.libelle,
                          'actes': l.actes.join(' ; '),
                          'valeur': l.valeur == null ? '$actNonCalculable (${l.motif})' : val(l.valeur, s.secteur.mode),
                        }
                    ],
                  ),
                ],
                const SizedBox(height: 16),
                TableauSigh(
                  key: const Key('actsec:non-rattaches'),
                  titre: 'Actes du catalogue rattachés à aucun secteur',
                  nomExport: 'activite-secteurs-non-rattaches',
                  proposerImport: false,
                  recherche: false,
                  messageVide: 'Tous les actes du catalogue sont rattachés à un secteur.',
                  colonnes: const [
                    ColonneTableau(cle: 'code', libelle: 'Code'),
                    ColonneTableau(cle: 'libelle', libelle: 'Acte'),
                    ColonneTableau(cle: 'nombre', libelle: 'Facturés sur la période', droite: true),
                  ],
                  lignes: [for (final n in r.nonRattaches) <String, Object?>{'id': n.code, 'code': n.code, 'libelle': n.libelle, 'nombre': nombre(n.nombre)}],
                ),
                if (r.horsRattachement.isNotEmpty) ...[
                  const SizedBox(height: 16),
                  TableauSigh(
                    key: const Key('actsec:hors'),
                    titre: 'Lignes facturées qu’aucun acte ni aucune catégorie ne rattache',
                    nomExport: 'activite-secteurs-hors-rattachement',
                    proposerImport: false,
                    recherche: false,
                    messageVide: '',
                    colonnes: const [
                      ColonneTableau(cle: 'libelle', libelle: 'Libellé facturé'),
                      ColonneTableau(cle: 'nombre', libelle: 'Nombre', droite: true),
                    ],
                    lignes: [for (final (i, n) in r.horsRattachement.indexed) <String, Object?>{'id': '$i', 'libelle': n.libelle, 'nombre': nombre(n.nombre)}],
                  ),
                ],
                if (r.remarques.isNotEmpty) ...[
                  const SizedBox(height: 16),
                  for (final x in r.remarques) Padding(padding: const EdgeInsets.only(bottom: 6), child: NoteSigh(x, key: Key('actsec:remarque:${r.remarques.indexOf(x)}'))),
                ],
              ]);
            }));
  }
}
