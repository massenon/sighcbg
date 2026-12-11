import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sigh_domaine/sigh_domaine.dart';

import '../../donnees/magasin.dart';
import '../../impression/piece.dart';
import '../../kit/kit.dart';
import '../../shell/contexte_ecran.dart';
import '../m4/mat_commun.dart';
import 'adm_commun.dart';
import 'qual_commun.dart';

/// LES RÉCLAMATIONS DES PATIENTS (vague 2, Direction, 06/12/2026) : enregistrées par service, suivies jusqu'à l'ACTION CORRECTIVE (obligatoire à la clôture,
/// `admRefusStatutReclamation`), imprimables ; et les AVIS PAR SERVICE (réclamations, note moyenne des réponses qui portent un service). Collection
/// `reclamations` ; rien ne se supprime (RG-14). Une commande refusée est absente.
class OngletReclamations extends StatelessWidget {
  const OngletReclamations({super.key});

  static const collection = 'reclamations';

  List<ChampDef> _champs(ContexteEcran c) => [
        const ChampDef(nom: 'date', libelle: 'Date de la réclamation', type: TypeChamp.date, requis: true),
        ChampDef(nom: 'service', libelle: 'Service concerné', type: TypeChamp.select, requis: optionsServices().isNotEmpty, options: optionsServices()),
        ChampDef(nom: 'patientCode', libelle: 'Patient (facultatif)', type: TypeChamp.select, col: ColChamp.plein, options: matOptionsPatients(c.magasin)),
        const ChampDef(nom: 'plaignant', libelle: 'Plaignant (si autre que le patient)'),
        const ChampDef(nom: 'canal', libelle: 'Canal (accueil, lettre, téléphone, enquête…)'),
        const ChampDef(nom: 'objet', libelle: 'Objet de la réclamation', type: TypeChamp.textarea, lignes: 3, requis: true, col: ColChamp.plein),
        ChampDef(nom: 'responsable', libelle: 'Responsable du traitement', type: TypeChamp.select, options: admOptionsAgents(c.magasin)),
      ];

  void _saisir(BuildContext ctx, ContexteEcran c, CollectionMagasin col, {Fiche? existante}) => admSaisir(ctx,
      col: col,
      champs: _champs(c),
      existante: existante,
      titreCreation: 'Nouvelle réclamation',
      entite: 'Réclamation',
      prefixeId: 'RCL',
      initiales: {'date': iso(c.aujourdhui)},
      detailToast: (f) => '${f['reference'] ?? ''}',
      fiche: (v, e) {
        if (e == null) {
          v['reference'] = numeroSuivant('qualite.reclamations', date: v['date'], existants: col.toutes);
          v['statutReclamation'] = 'ouverte';
        }
        final p = matPatientDe(c.magasin, v['patientCode']);
        v['patient'] = p == null ? null : '${p['nom']} ${p['prenom']}';
        return admSansNuls(v);
      });

  void _traiter(BuildContext ctx, ContexteEcran c, CollectionMagasin col, Fiche r) {
    final ctl = ControleurFormulaire([
      ChampDef(nom: 'statutReclamation', libelle: 'Statut', type: TypeChamp.select, requis: true, options: [for (final e in admStatutsReclamation.entries) OptionChamp(e.key, e.value.$1)]),
      const ChampDef(nom: 'actionCorrective', libelle: 'Action corrective', type: TypeChamp.textarea, lignes: 3, col: ColChamp.plein, aide: 'Obligatoire pour clôturer.'),
      const ChampDef(nom: 'reponse', libelle: 'Réponse faite au plaignant', type: TypeChamp.textarea, lignes: 2, col: ColChamp.plein),
    ], {'statutReclamation': admStatutReclamationCode(r) == 'ouverte' ? 'en_traitement' : 'cloturee', 'actionCorrective': r['actionCorrective'], 'reponse': r['reponse']});
    afficherModale<void>(ctx,
        titre: 'Traiter la réclamation ${r['reference']}',
        taille: TailleModale.md,
        corps: FormulaireSigh(controleur: ctl),
        pied: (fermer) => [
              BoutonSigh(libelle: 'Annuler', variante: VarianteBouton.secondaire, onPressed: fermer),
              BoutonSigh(
                  libelle: 'Enregistrer',
                  icone: LucideIcons.save,
                  onPressed: () {
                    final v = ctl.valider();
                    if (v == null) return;
                    final vers = '${v['statutReclamation']}';
                    final refus = admRefusStatutReclamation(r, vers, actionCorrective: '${v['actionCorrective'] ?? ''}');
                    if (refus != null) {
                      ToastsSigh.afficher(ctx, refus.motif, type: TypeToast.erreur, detail: refus.geste);
                      return;
                    }
                    final annuler = col.mettreAJour(r['id'], {
                      'statutReclamation': vers,
                      'actionCorrective': v['actionCorrective'],
                      'reponse': v['reponse'],
                      if (vers == 'cloturee') ...{'clotureeLe': c.aujourdhui.toIso8601String(), 'clotureePar': acteur(c).nom},
                    });
                    fermer();
                    ToastsSigh.afficher(ctx, 'Réclamation « ${admStatutsReclamation[vers]!.$1} ».', type: TypeToast.succes, detail: '${r['reference']}', annuler: annuler);
                  }),
            ]);
  }

  void _imprimer(BuildContext ctx, Fiche r) => matImprimer(ctx,
      titre: 'Fiche de réclamation',
      sousTitre: '${r['reference']}',
      cartouche: [
        ('Référence', '${r['reference']}'),
        ('Date', admDateFR(r['date'])),
        ('Service', '${r['service'] ?? '—'}'),
        ('Patient', '${r['patient'] ?? '—'}'),
        ('Statut', admStatutsReclamation[admStatutReclamationCode(r)]!.$1),
        ('Responsable', '${r['responsable'] ?? '—'}'),
      ],
      blocs: [
        const BlocTexte('Objet', gras: true),
        BlocTexte('${r['objet'] ?? ''}'),
        const BlocTexte('Action corrective', gras: true),
        BlocTexte(matVrai(r['actionCorrective']) ? '${r['actionCorrective']}' : 'Non encore définie.'),
        if (matVrai(r['reponse'])) ...[const BlocTexte('Réponse au plaignant', gras: true), BlocTexte('${r['reponse']}')],
      ],
      signatures: const [Signature('Le Responsable qualité'), Signature('La Direction', qualite: PaiQualite.daf)]);

  @override
  Widget build(BuildContext context) {
    final c = ContexteEcran.of(context);
    final col = c.magasin.collection(collection);
    final reponses = colReponses(c.magasin);
    return ListenableBuilder(
        listenable: Listenable.merge([col, reponses]),
        builder: (context, _) {
          final rows = col.actives;
          final ouvertes = rows.where((r) => admStatutReclamationCode(r) == 'ouverte').length;
          final enCours = rows.where((r) => admStatutReclamationCode(r) == 'en_traitement').length;
          final avis = admAvisParService(rows, reponses.actives, note: admNoteReponse);
          return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            KpiGrilleSigh(kpis: [
              KpiSigh(libelle: 'Réclamations', valeur: nombre(rows.length), icone: LucideIcons.messageSquareWarning, ton: TonSigh.navy),
              KpiSigh(libelle: 'Ouvertes', valeur: nombre(ouvertes), icone: LucideIcons.circleAlert, ton: ouvertes > 0 ? TonSigh.danger : TonSigh.succes),
              KpiSigh(libelle: 'En traitement', valeur: nombre(enCours), icone: LucideIcons.loader, ton: TonSigh.attention),
              KpiSigh(libelle: 'Clôturées', valeur: nombre(rows.length - ouvertes - enCours), icone: LucideIcons.circleCheck, ton: TonSigh.succes),
            ]),
            const SizedBox(height: 16),
            TableauSigh(
              titre: 'Réclamations',
              lignes: rows,
              taillePage: 12,
              nomExport: 'reclamations',
              triInitial: 'date',
              sensInitial: 'desc',
              messageVide: 'Aucune réclamation enregistrée.',
              filtres: [
                FiltreTableau(nom: 'statutReclamation', libelle: 'Statut', options: [for (final e in admStatutsReclamation.entries) OptionChamp(e.key, e.value.$1)], correspond: (r, v) => admStatutReclamationCode(r) == v),
                filtreService(nom: 'service'),
              ],
              actions: [
                if (c.droit.editer) BoutonSigh(libelle: 'Nouvelle réclamation', icone: LucideIcons.plus, taille: TailleBouton.sm, onPressed: () => _saisir(context, c, col)),
              ],
              archivage: ArchivageLot(collection: col, droit: c.droit.annuler),
              actionsLigne: (ctx, r) => [
                BoutonIcone(icone: LucideIcons.printer, libelle: 'Imprimer la fiche (PDF)', onPressed: () => _imprimer(ctx, r)),
                if (c.droit.editer && admStatutReclamationCode(r) != 'cloturee') ...[
                  BoutonIcone(icone: LucideIcons.clipboardCheck, libelle: 'Traiter', onPressed: () => _traiter(ctx, c, col, r)),
                  BoutonIcone(icone: LucideIcons.pencil, libelle: 'Modifier', onPressed: () => _saisir(ctx, c, col, existante: r)),
                ],
              ],
              colonnes: [
                ColonneTableau(cle: 'reference', libelle: 'N°', sansCoupure: true, rendu: (_, r) => matRef(r['reference'])),
                ColonneTableau(cle: 'date', libelle: 'Date', sansCoupure: true, texte: (r) => admDateFR(r['date'])),
                ColonneTableau(cle: 'service', libelle: 'Service', texte: (r) => '${r['service'] ?? '—'}'),
                const ColonneTableau(cle: 'objet', libelle: 'Objet'),
                ColonneTableau(cle: 'actionCorrective', libelle: 'Action corrective', texte: (r) => matVrai(r['actionCorrective']) ? '${r['actionCorrective']}' : '—'),
                ColonneTableau(
                    cle: 'statutReclamation',
                    libelle: 'Statut',
                    texte: (r) => admStatutsReclamation[admStatutReclamationCode(r)]!.$1,
                    rendu: (_, r) {
                      final x = admStatutsReclamation[admStatutReclamationCode(r)]!;
                      return BadgeSigh(x.$1, ton: matTon(x.$2));
                    }),
              ],
            ),
            const SizedBox(height: 16),
            CarteSigh(
                titre: 'Avis par service',
                child: MiniTableauSigh(vide: 'Aucun avis rattaché à un service.', colonnes: [
                  ColonneMini('Service', (x) => '${x['service']}'),
                  ColonneMini('Réclamations', (x) => '${x['reclamations']}', droite: true),
                  ColonneMini('Dont ouvertes', (x) => '${x['ouvertes']}', droite: true),
                  ColonneMini('Réponses notées', (x) => '${x['reponses']}', droite: true),
                  ColonneMini('Note moyenne', (x) => x['note'] == null ? 'non calculable' : '${x['note']} / 5', droite: true),
                ], lignes: [
                  for (final a in avis) {'service': a.service, 'reclamations': a.reclamations, 'ouvertes': a.ouvertes, 'reponses': a.reponses, 'note': a.noteMoyenne}
                ])),
            sourceQual('Réclamations enregistrées et réponses aux enquêtes qui portent un service — recalculé à chaque affichage.'),
          ]);
        });
  }
}
