import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sigh_domaine/sigh_domaine.dart';

import '../../donnees/magasin.dart' show Fiche;
import '../../donnees/ventilation_assureur_poste.dart';
import '../../kit/kit.dart';
import '../../shell/contexte_ecran.dart';
import 'commun.dart';
import 'recouvrement.dart';

/// `m9-rejets` — « Rejets & contestations (retours assureurs) » (Direction, 08/12/2026) : les rejets d'une compagnie DOSSIER PAR DOSSIER, toutes factures à la compagnie confondues,
/// avec les issues EXISTANTES (aucun second circuit) : (a) recours — le dossier est corrigé et re-soumis sur la facture suivante, la créance passe en litige (416100) et revient au compte de
/// la compagnie (411120) dès que le recours est accepté ; (b) report sur le patient (créance 411110) ; (c) perte sur créance (651100 sous le seuil réglé ; au-delà, ou HAO 831000 : la
/// Direction). Puis les PIÈCES DES DOSSIERS : un dossier sans pièce exigée par sa compagnie n'entre pas dans la facture à la compagnie.
///
/// Aucune règle ici : `ass_recouvrement.dart`, `ass_ventilation.dart`, `ass_partenaires.dart` ; l'écriture passe par `donnees/`.
class EcranRejetsContestations extends StatelessWidget with EcranMaquette {
  const EcranRejetsContestations({super.key});

  @override
  String get titre => 'Rejets & contestations (retours assureurs)';

  @override
  String get description => 'Les dossiers rejetés par les compagnies, un par un : motif, issue (recours et refacturation, report sur le patient, perte sur créance) et pièces exigées.';

  @override
  String get regle =>
      'Un rejet se lettre sur la facture à la compagnie (« Facture mère assurance ») ; son issue se prend une fois. Recours : la créance passe en litige (416100) et revient au compte de la compagnie (411120) dès que le recours est accepté ou réintégré. Report sur le patient : créance 411110. Perte : 651100 sous le seuil réglé ; au-delà, ou en charge HAO (831000), la Direction décide. Jamais une remise.';

  static TonSigh _ton(String etat) => switch (etat) {
        'litige' => TonSigh.danger,
        'recours' => TonSigh.attention,
        'resoumis' || 'accepte' => TonSigh.info,
        'patient' => TonSigh.navy,
        _ => TonSigh.neutre,
      };

  void _accepter(BuildContext ctx, ContexteEcran c, Fiche r) {
    final ctl = ControleurFormulaire(const [
      ChampDef(nom: 'referenceAccord', libelle: 'Référence de l’acceptation (courrier, accord de l’assureur)', requis: true, col: ColChamp.plein),
    ], const {});
    afficherModale<void>(ctx,
        titre: 'Recours accepté — ${r['factureNumero'] ?? r['cle']}',
        sousTitre: '${r['compagnie']} : ${money(r['rejete'])}. La créance litigieuse revient au compte de la compagnie (écriture en brouillon).',
        corps: FormulaireSigh(controleur: ctl),
        pied: (fermer) => [
              BoutonSigh(libelle: 'Annuler', variante: VarianteBouton.secondaire, onPressed: fermer),
              BoutonSigh(
                  key: const Key('rejets:accepter-enregistrer'),
                  libelle: 'Constater l’acceptation',
                  icone: LucideIcons.check,
                  onPressed: () {
                    final v = ctl.valider();
                    if (v == null) return;
                    final res = accepterRecours(c.magasin, '${r['mereId']}', r['cle'], role: c.role, maintenant: c.aujourdhui, reference: '${v['referenceAccord'] ?? ''}', auteur: acteur(c).nom);
                    if (!res.ok) {
                      ToastsSigh.afficher(ctx, 'Refusé (${res.refus!.code}).', type: TypeToast.erreur, detail: '${res.refus!.motif} ${res.refus!.geste}', duree: const Duration(seconds: 12));
                      return;
                    }
                    fermer();
                    ToastsSigh.afficher(ctx, 'Recours accepté : la créance revient au compte de la compagnie.', type: TypeToast.succes, annuler: res.annuler, messageAnnulation: 'Acceptation annulée.');
                  }),
            ]);
  }

  void _pointer(BuildContext ctx, ContexteEcran c, Fiche f, List<String> exigees, Set<String> deja) {
    final ctl = ControleurFormulaire([
      ChampDef(
          nom: 'pieces',
          libelle: 'Pièces reçues',
          type: TypeChamp.multiselect,
          col: ColChamp.plein,
          options: [for (final e in assPiecesExigibles) OptionChamp(e.code, e.libelle)],
          aide: 'Exigées par la compagnie : ${exigees.map(assLibellePiece).join(', ')}. Le bon de prise en charge est fourni quand la facture porte son numéro.'),
    ], {
      'pieces': deja.toList()
    });
    afficherModale<void>(ctx,
        titre: 'Pièces du dossier ${f['numero']}',
        sousTitre: '${f['patient'] ?? ''} — ${f['assureur'] ?? ''}. Un nouveau pointage ; la facture n’est pas modifiée.',
        corps: FormulaireSigh(controleur: ctl),
        pied: (fermer) => [
              BoutonSigh(libelle: 'Annuler', variante: VarianteBouton.secondaire, onPressed: fermer),
              BoutonSigh(
                  key: const Key('pieces:enregistrer'),
                  libelle: 'Enregistrer le pointage',
                  icone: LucideIcons.check,
                  onPressed: () {
                    final v = ctl.valider();
                    if (v == null) return;
                    final pieces = [for (final x in (v['pieces'] is List ? v['pieces'] as List : const [])) '$x'];
                    final res = pointerPiecesDossier(c.magasin, '${f['id']}', pieces, maintenant: DateTime.now(), auteur: acteur(c).nom);
                    if (!res.ok) {
                      ToastsSigh.afficher(ctx, 'Refusé (${res.refus!.code}).', type: TypeToast.erreur, detail: '${res.refus!.motif} ${res.refus!.geste}');
                      return;
                    }
                    fermer();
                    ToastsSigh.afficher(ctx, 'Pièces pointées.', type: TypeToast.succes, annuler: res.annuler);
                  }),
            ]);
  }

  @override
  Widget build(BuildContext context) {
    final c = ContexteEcran.of(context);
    return ListenableBuilder(
        listenable: ecoute(c, ['facturesMere', 'factures', 'assureurs', 'ecritures', assColPiecesDossiers]),
        builder: (context, _) {
          final meres = actives(c, 'facturesMere');
          final rejets = assRejetsATraiter(meres);
          double som(bool Function(Fiche) f) => rejets.where(f).fold(0.0, (a, r) => a + n(r['rejete']));
          final assureurs = actives(c, 'assureurs');
          final pointages = actives(c, assColPiecesDossiers);
          final reclamees = {for (final m in meres) for (final x in (m['piecesFilles'] as List? ?? const [])) '$x'};
          final dossiers = <Fiche>[
            for (final f in assFacturesAssurance(actives(c, 'factures')))
              if (!reclamees.contains('${f['numero']}'))
                () {
                  final a = compagnieDe(assureurs, f['assureur']);
                  final exigees = assPiecesExigeesPour(f, a);
                  final manque = assPiecesManquantes(f, a, pointages: pointages);
                  return <String, Object?>{...f, '_exigees': exigees, '_manque': manque, 'etatPieces': manque.isEmpty ? 'complet' : 'manquante'};
                }()
          ].where((f) => (f['_exigees'] as List).isNotEmpty).toList();
          final peut = peutLettrer(c);
          return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            KpiGrilleSigh(kpis: [
              KpiSigh(libelle: 'En litige', valeur: money(som((r) => r['etat'] == 'litige')), indice: 'issue à décider', icone: LucideIcons.scale, ton: TonSigh.danger),
              KpiSigh(libelle: 'En recours', valeur: money(som((r) => r['etat'] == 'recours' || r['etat'] == 'resoumis')), indice: 'corrigés et refacturés', icone: LucideIcons.rotateCcw, ton: TonSigh.attention),
              KpiSigh(libelle: 'Reportés sur les patients', valeur: money(som((r) => r['etat'] == assIssuePatient)), indice: 'créance 411110', icone: LucideIcons.userRound, ton: TonSigh.info),
              KpiSigh(libelle: 'Pertes sur créance', valeur: money(som((r) => r['etat'] == assIssuePerte)), indice: 'jamais une remise', icone: LucideIcons.circleOff, ton: TonSigh.neutre),
            ]),
            const SizedBox(height: 16),
            TableauSigh(
              key: const Key('rejets:tableau'),
              titre: 'Rejets, dossier par dossier',
              lignes: rejets,
              taillePage: 15,
              nomExport: 'rejets-assureurs',
              proposerImport: false,
              messageVide: 'Aucun rejet : les factures aux compagnies lettrées n’en portent pas.',
              indiceVide: 'Un rejet se saisit au lettrage de la facture à la compagnie (« Facture mère assurance » › « Lettrer »).',
              filtres: [
                FiltreTableau(nom: 'compagnieCode', libelle: 'Compagnie', options: [for (final a in assureurs) OptionChamp('${a['code']}', '${a['nom']}')]),
                FiltreTableau(nom: 'motifCode', libelle: 'Motif', options: [for (final e in assMotifsRejet) OptionChamp(e.code, e.libelle)]),
                FiltreTableau(nom: 'etat', libelle: 'État', options: [for (final e in assEtatsRejet.entries) OptionChamp(e.key, e.value)]),
              ],
              colonnes: [
                ColonneTableau(cle: 'mereNumero', libelle: 'Facture à la compagnie', sansCoupure: true, texte: (r) => '${r['mereNumero']}', rendu: (_, r) => monoTexte(r['mereNumero'], poids: FontWeight.w600)),
                const ColonneTableau(cle: 'compagnie', libelle: 'Compagnie'),
                ColonneTableau(cle: 'factureNumero', libelle: 'Dossier (facture patient)', texte: (r) => '${r['factureNumero'] ?? r['cle']}'),
                ColonneTableau(cle: 'patientNom', libelle: 'Patient', texte: (r) => '${r['patientNom'] ?? ''}'),
                ColonneTableau(cle: 'rejete', libelle: 'Rejeté', droite: true, texte: (r) => m(r['rejete']), rendu: (_, r) => montantFort(n(r['rejete']))),
                ColonneTableau(cle: 'motifLibelle', libelle: 'Motif', texte: (r) => '${r['motifLibelle'] ?? ''}${'${r['note'] ?? ''}'.isEmpty ? '' : ' — ${r['note']}'}'),
                ColonneTableau(cle: 'etatLibelle', libelle: 'État', texte: (r) => '${r['etatLibelle']}', rendu: (_, r) => BadgeSigh('${r['etatLibelle']}', ton: _ton('${r['etat']}'))),
              ],
              actionsLigne: (ctx, r) {
                final mere = meres.where((x) => x['id'] == r['mereId']).firstOrNull;
                return [
                  if (peut && r['etat'] == 'litige' && mere != null)
                    BoutonIcone(icone: LucideIcons.gitBranch, libelle: 'Décider de l’issue (recours, report sur le patient, perte)', onPressed: () => ouvrirIssuesBordereau(ctx, c, mere)),
                  if (peut && (r['etat'] == 'recours' || r['etat'] == 'resoumis'))
                    BoutonIcone(key: Key('rejets:accepter:${r['id']}'), icone: LucideIcons.badgeCheck, libelle: 'Recours accepté par l’assureur', onPressed: () => _accepter(ctx, c, r)),
                ];
              },
            ),
            const SizedBox(height: 8),
            const NoteSigh(
                'Contestation : le recours part avec sa pièce justificative et entre dans la prochaine facture à la compagnie ; il reste en litige tant que cette facture n’est pas validée ou que l’assureur ne l’a pas accepté. Un rejet irrécouvrable est une perte sur créance, jamais une remise.',
                icone: LucideIcons.info),
            const SizedBox(height: 24),
            TableauSigh(
              key: const Key('pieces:tableau'),
              titre: 'Pièces des dossiers (exigées par la compagnie)',
              lignes: dossiers,
              taillePage: 10,
              nomExport: 'pieces-dossiers-assurance',
              proposerImport: false,
              messageVide: 'Aucun dossier à facturer n’est soumis à des pièces exigées.',
              indiceVide: 'Les pièces exigées se règlent sur la fiche de chaque compagnie (« Compagnies partenaires »). Un dossier « Pièce manquante » n’entre pas dans la facture à la compagnie.',
              filtres: [
                const FiltreTableau(nom: 'etatPieces', libelle: 'Pièces', options: [OptionChamp('manquante', 'Pièce manquante'), OptionChamp('complet', 'Complet')]),
              ],
              colonnes: [
                ColonneTableau(cle: 'numero', libelle: 'Dossier', sansCoupure: true, texte: (f) => '${f['numero']}', rendu: (_, f) => monoTexte(f['numero'])),
                ColonneTableau(cle: 'date', libelle: 'Date', texte: (f) => dateDe(f['date'])),
                ColonneTableau(cle: 'patient', libelle: 'Patient', texte: (f) => '${f['patient'] ?? ''}'),
                ColonneTableau(cle: 'assureur', libelle: 'Compagnie', texte: (f) => '${f['assureur'] ?? ''}'),
                ColonneTableau(cle: 'partAssurance', libelle: 'Part assureur', droite: true, texte: (f) => m(f['partAssurance'])),
                ColonneTableau(
                    cle: 'etatPieces',
                    libelle: 'Pièces',
                    texte: (f) => (f['_manque'] as List).isEmpty ? 'Complet' : 'Pièce manquante : ${(f['_manque'] as List).map(assLibellePiece).join(', ')}',
                    rendu: (_, f) => (f['_manque'] as List).isEmpty
                        ? const BadgeSigh('Complet', ton: TonSigh.succes)
                        : BadgeSigh('Pièce manquante : ${(f['_manque'] as List).map(assLibellePiece).join(', ')}', ton: TonSigh.danger)),
              ],
              actionsLigne: (ctx, f) => [
                if (c.droit.editer)
                  BoutonIcone(
                      icone: LucideIcons.listChecks,
                      libelle: 'Pointer les pièces reçues',
                      onPressed: () => _pointer(ctx, c, f, [for (final x in f['_exigees'] as List) '$x'], assPiecesPointees(f, pointages))),
              ],
            ),
          ]);
        });
  }
}
