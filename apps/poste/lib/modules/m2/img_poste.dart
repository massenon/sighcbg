import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sigh_domaine/sigh_domaine.dart';

import '../../core/jetons_shell.dart';
import '../../kit/kit.dart';
import '../../shell/contexte_ecran.dart';
import 'img_commun.dart';
import 'img_demandes.dart';
import 'img_parcours.dart';
import '../m10/rhc_assurance_m10.dart' show apPeutExecuterBon;

/// `m2-dashboard-imagerie` — « Poste d’imagerie médicale » : le premier regard du poste. Il LIT les registres (demandes, comptes rendus, tâches), il
/// n'ouvre aucune saisie propre : la donnée n'existe qu'une fois.
class EcranPosteImagerie extends StatelessWidget with EcranMaquette {
  const EcranPosteImagerie({super.key});

  @override
  String get titre => 'Poste d’imagerie médicale';

  @override
  String get description =>
      'Le premier regard du poste : les examens payés à exécuter, les comptes rendus en rédaction, la file d’attente.';

  @override
  String get regle =>
      'Un examen ne s’exécute qu’une fois réglé — à la caisse (MECeF), en tiers payant (M9) ou par un bon de prise en charge du personnel (M10) : la file du poste les réunit. Ce tableau LIT les registres, il n’ouvre aucune saisie propre : la donnée n’existe qu’une fois.';

  // « Vérifier un bon M10 » (Direction, 06/12/2026) : la modale du module M10, appelée au nom du poste d'imagerie ; ABSENTE pour un profil qui ne peut pas l'exécuter.
  @override
  List<Widget> actionsEntete(BuildContext context) {
    final c = ContexteEcran.maybeOf(context);
    if (c == null || !apPeutExecuterBon(c)) return const [];
    return [
      BoutonSigh(
          key: const Key('img:verifier-bon'),
          libelle: 'Vérifier un bon',
          icone: LucideIcons.scanLine,
          taille: TailleBouton.sm,
          variante: VarianteBouton.secondaire,
          onPressed: () => verifierBonM10(context)),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final c = ContexteEcran.of(context);
    final m = c.magasin;
    final dems = m.collection('demandesImagerie');
    final crs = m.collection('resultatsImagerie');
    return ListenableBuilder(
      listenable: Listenable.merge([dems, crs, m.collection('examensImagerie'), m.collection('bonsPersonnel'), m.collection('clichesImagerie'), m.collection('factures')]),
      builder: (context, _) {
        final p = posteImagerie(
            demandes: dems.actives,
            comptesRendus: crs.actives,
            catalogue: catalogueExamens(m),
            moisCourant: iso(c.aujourdhui).substring(0, 7));
        final jour = imgIndicateursDuJour(demandes: dems.actives, comptesRendus: crs.actives, catalogue: catalogueExamens(m), jour: iso(c.aujourdhui));
        // LA FILE UNIFIÉE (Direction, 06/12/2026) : les examens réglés (caisse ou tiers payant), ceux dont le compte rendu est en rédaction, ceux validés AUJOURD'HUI, et les
        // examens portés par un bon M10 valide qui n'ont pas encore leur demande. Les statuts de paiement et d'examen sont LUS, jamais saisis.
        final aRealiser = [
          for (final d in dems.actives)
            if (d['statut'] == 'payee' || d['statut'] == 'executee' || (d['statut'] == 'validee' && '${d['valideLe'] ?? ''}'.startsWith(iso(c.aujourdhui))))
              {...d, '_paiement': statutsPaiement(m, d).toList(), '_examen': statutExamen(m, d)},
          for (final b in imgExamensDesBons(bons: m.collection('bonsPersonnel').actives, catalogue: catalogueExamens(m), demandes: dems.actives))
            {
              'id': 'BON:${b.bon['id']}:${b.ligne['id']}',
              'reference': '${b.bon['numero']}',
              'dateHeure': b.bon['date'],
              'patient': b.bon['beneficiaire'],
              'examen': b.examen['label'],
              'examenCode': b.examen['code'],
              'urgent': false,
              '_paiement': [imgPaiementBonM10],
              '_examen': imgExamenARealiser,
              '_bon': b.bon,
              '_ligne': b.ligne,
              '_examenFiche': b.examen,
            },
        ];
        final rienAExecuter = !aRealiser.any((r) => r['_bon'] != null || r['statut'] == 'payee');
        return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              KpiGrilleSigh(kpis: [
                KpiSigh(
                    libelle: 'Payés — à exécuter',
                    valeur: nombre(p.payees.length),
                    icone: LucideIcons.scanLine,
                    ton: p.payees.isNotEmpty ? TonSigh.attention : TonSigh.succes,
                    indice: p.payees.isNotEmpty
                        ? 'Le premier regard du poste'
                        : 'Rien n’attend'),
                KpiSigh(
                    libelle: 'En attente de caisse',
                    valeur: nombre(p.attente.length),
                    icone: LucideIcons.wallet,
                    ton: TonSigh.neutre,
                    indice: 'Visibles, non exécutables'),
                KpiSigh(
                    libelle: 'CR en rédaction',
                    valeur: nombre(p.redaction.length),
                    icone: LucideIcons.pencil,
                    ton: p.redaction.isNotEmpty ? TonSigh.info : TonSigh.neutre),
                KpiSigh(
                    libelle: 'Rendus ce mois-ci',
                    valeur: nombre(p.rendusMois.length),
                    icone: LucideIcons.fileCheck2,
                    ton: TonSigh.succes),
              ]),
              const SizedBox(height: 16),
              if (rienAExecuter) ...[
                const CarteSigh(
                    titre: 'À exécuter',
                    child: VideSigh(
                        'Aucun examen réglé en attente : rien ne vous attend.',
                        icone: LucideIcons.circleCheck)),
                if (aRealiser.isNotEmpty) const SizedBox(height: 16),
              ],
              if (aRealiser.isNotEmpty)
                TableauSigh(
                  titre: 'À exécuter — examens réglés',
                  lignes: aRealiser,
                  taillePage: 8,
                  nomExport: 'imagerie-a-executer',
                  triInitial: 'dateHeure',
                  sensInitial: 'asc',
                  // Filtres de la file (Direction, 06/12/2026) : la modalité (lue au catalogue) et la priorité.
                  filtres: [
                    FiltreTableau(
                        nom: 'modalite',
                        libelle: 'Modalité',
                        options: [for (final x in modalitesDemandeImagerie) OptionChamp(x.code, x.libelle)],
                        correspond: (r, v) => modaliteDemandeDeExamen(catalogueExamens(m), r['examenCode']) == v),
                    FiltreTableau(
                        nom: 'urgent',
                        libelle: 'Priorité',
                        options: const [OptionChamp('true', 'Urgentes'), OptionChamp('false', 'Courantes')],
                        correspond: (r, v) => (r['urgent'] == true) == (v == 'true')),
                    FiltreTableau(
                        nom: 'paiement',
                        libelle: 'Paiement',
                        options: [for (final s in imgStatutsPaiement) if (s.$1 != imgPaiementAttente) OptionChamp(s.$1, s.$2)],
                        correspond: (r, v) => (r['_paiement'] as List).contains(v)),
                    FiltreTableau(
                        nom: 'etatExamen',
                        libelle: 'Examen',
                        options: [for (final s in imgStatutsExamen) OptionChamp(s.$1, s.$2)],
                        correspond: (r, v) => r['_examen'] == v),
                  ],
                  colonnes: [
                    ColonneTableau(
                        cle: 'reference',
                        libelle: 'N°',
                        rendu: (_, r) =>
                            Text('${r['reference']}', style: styleMono)),
                    const ColonneTableau(cle: 'patient', libelle: 'Patient'),
                    const ColonneTableau(cle: 'examen', libelle: 'Examen'),
                    ColonneTableau(
                        cle: 'urgent',
                        libelle: 'Priorité',
                        texte: (r) => r['urgent'] == true ? 'Urgent' : 'Courante',
                        rendu: (_, r) => r['urgent'] == true
                            ? const BadgeSigh('Urgent', ton: TonSigh.danger)
                            : const Text('Courante',
                                style: TextStyle(
                                    color: JetonsShell.slate400,
                                    fontSize: 12,
                                    height: 16 / 12))),
                    ColonneTableau(
                        cle: '_paiement',
                        libelle: 'Paiement',
                        texte: (r) => [for (final s in (r['_paiement'] as List)) imgLibellePaiement('$s')].join(' · '),
                        rendu: (_, r) => Wrap(spacing: 4, runSpacing: 4, children: [
                              for (final s in (r['_paiement'] as List))
                                BadgeSigh(imgLibellePaiement('$s'), ton: s == imgPaiementBonM10 ? TonSigh.navy : (s == imgPaiementTiersPayant ? TonSigh.info : TonSigh.succes)),
                            ])),
                    ColonneTableau(
                        cle: '_examen',
                        libelle: 'Examen (état)',
                        texte: (r) => r['_examen'] == null ? '' : imgLibelleExamen('${r['_examen']}'),
                        rendu: (_, r) => r['_examen'] == null
                            ? const SizedBox.shrink()
                            : BadgeSigh(imgLibelleExamen('${r['_examen']}'),
                                ton: switch ('${r['_examen']}') {
                                  imgExamenValide => TonSigh.succes,
                                  imgExamenCrRedaction => TonSigh.info,
                                  imgExamenClichesAcquis => TonSigh.navy,
                                  _ => TonSigh.attention,
                                })),
                  ],
                  actionsLigne: (ctx, r) => [
                    // Un examen d'un bon M10 sans demande : « Démarrer l'examen » re-vérifie le bon (exécution enregistrée), ouvre la demande réglée, démarre.
                    if (c.droit.editer && r['_bon'] != null)
                      BoutonSigh(
                          key: Key('img:demarrer:${r['id']}'),
                          libelle: 'Démarrer l’examen',
                          icone: LucideIcons.play,
                          taille: TailleBouton.sm,
                          onPressed: () => demarrerDepuisBon(ctx, (r['_bon'] as Map).cast<String, Object?>(), (r['_ligne'] as Map).cast<String, Object?>(),
                              (r['_examenFiche'] as Map).cast<String, Object?>())),
                    if (c.droit.editer && r['_bon'] == null && r['statut'] == 'payee' && r['examenDemarreLe'] == null)
                      BoutonSigh(
                          key: Key('img:demarrer:${r['id']}'),
                          libelle: 'Démarrer l’examen',
                          icone: LucideIcons.play,
                          taille: TailleBouton.sm,
                          variante: VarianteBouton.secondaire,
                          onPressed: () => demarrerExamen(ctx, dems.parId(r['id'])!)),
                    if (c.droit.editer && r['_bon'] == null && (r['statut'] == 'payee' || r['statut'] == 'executee'))
                      BoutonSigh(
                          libelle: r['statut'] == 'payee' ? 'Saisir le CR' : 'Poursuivre le CR',
                          icone: LucideIcons.filePenLine,
                          taille: TailleBouton.sm,
                          onPressed: () => saisirCompteRendu(ctx, dems.parId(r['id'])!)),
                  ],
                ),
              const SizedBox(height: 16),
              // Les cinq modalités d'un coup d'œil : où la charge se trouve, et le tableau où la traiter.
              TableauSigh(
                titre: 'Activité par modalité',
                lignes: [
                  for (final l in p.parModalite)
                    {
                      'label': l.modalite.libelle,
                      'ecran': l.modalite.ecran,
                      'icone': l.modalite.icone,
                      'attente': l.attente,
                      'payees': l.payees,
                      'redaction': l.redaction,
                      'rendus': l.rendus,
                      'jourDemandes': jour.firstWhere((j) => j.modalite.code == l.modalite.code).demandes,
                      'jourDemarres': jour.firstWhere((j) => j.modalite.code == l.modalite.code).demarres,
                      'jourRendus': jour.firstWhere((j) => j.modalite.code == l.modalite.code).rendus,
                    }
                ],
                taillePage: 5,
                recherche: false,
                nomExport: 'imagerie-par-modalite',
                colonnes: [
                  ColonneTableau(
                      cle: 'label',
                      libelle: 'Modalité',
                      rendu: (_, r) => Row(mainAxisSize: MainAxisSize.min, children: [
                            Icon(iconeModalite('${r['icone']}'),
                                size: 16, color: JetonsShell.navy600),
                            const SizedBox(width: 8),
                            Flexible(
                                child: Text('${r['label']}',
                                    style: const TextStyle(
                                        color: JetonsShell.slate800,
                                        fontSize: 14,
                                        height: 20 / 14,
                                        fontWeight: FontWeight.w500))),
                          ])),
                  const ColonneTableau(
                      cle: 'attente', libelle: 'Attente caisse', droite: true),
                  ColonneTableau(
                      cle: 'payees',
                      libelle: 'À exécuter',
                      droite: true,
                      texte: (r) => '${r['payees']}',
                      rendu: (_, r) => (r['payees'] as int) > 0
                          ? Text('${r['payees']}',
                              style: const TextStyle(
                                  color: JetonsShell.warning700,
                                  fontSize: 14,
                                  height: 20 / 14,
                                  fontWeight: FontWeight.w600))
                          : const Text('0',
                              style: TextStyle(
                                  color: JetonsShell.slate700,
                                  fontSize: 14,
                                  height: 20 / 14))),
                  const ColonneTableau(
                      cle: 'redaction',
                      libelle: 'CR en rédaction',
                      droite: true),
                  const ColonneTableau(
                      cle: 'rendus', libelle: 'Rendus ce mois', droite: true),
                  // Les indicateurs DU JOUR par modalité (Direction, 06/12/2026) : demandes reçues, examens démarrés, comptes rendus rendus aujourd'hui.
                  const ColonneTableau(cle: 'jourDemandes', libelle: 'Demandes du jour', droite: true),
                  const ColonneTableau(cle: 'jourDemarres', libelle: 'Démarrés du jour', droite: true),
                  const ColonneTableau(cle: 'jourRendus', libelle: 'Rendus du jour', droite: true),
                ],
                // Jamais de porte vers un tableau fermé au profil (RG-13) : la coque refuse l'ouverture d'un écran fermé (écart E104).
                alClicLigne: (r) => c.aller('${r['ecran']}'),
              ),
              const SizedBox(height: 16),
              FileAttenteSigh(
                type: 'imagerie',
                titre: 'File d’attente du poste',
                vide: 'Aucune tâche d’imagerie en file.',
                icone: LucideIcons.scanLine,
                // Dans la maquette, `K.fileAttente('imagerie', …)` ne reçoit pas d'`onAction` : le bouton ne fait rien (écart E105).
                surAction: (_, __) {},
              ),
            ]);
      },
    );
  }
}
