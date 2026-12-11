import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sigh_domaine/sigh_domaine.dart';

import '../../core/jetons_shell.dart';
import '../../donnees/magasin.dart' show Fiche;
import '../../donnees/ventilation_assureur_poste.dart';
import '../../kit/kit.dart';
import '../../shell/contexte_ecran.dart';
import 'commun.dart';

/// `m9-encaissements` — « Encaissements & ventilation des paiements assureurs » (Direction, 08/12/2026) : la saisie des BORDEREAUX DE RÈGLEMENT reçus des compagnies (virement ou chèque
/// global), leur VENTILATION sur plusieurs factures à la compagnie (lettrage de la créance 411120), l'AIB saisie à chaque facture (retenue par l'assureur : AIB subi 449200 ; ajoutée par la
/// clinique : 447000), les FRAIS BANCAIRES et le RESTE À VENTILER (comptes proposés, à valider par le comptable), la banque (521100 pour un virement, selon la correspondance des modes).
/// Chaque part s'écrit par la règle EXISTANTE du règlement d'une facture à la compagnie : aucun second circuit. Aucune règle ici (`ass_ventilation.dart`).
class EcranEncaissementsAssureurs extends StatelessWidget with EcranMaquette {
  const EcranEncaissementsAssureurs({super.key});

  @override
  String get titre => 'Encaissements & ventilation des paiements assureurs';

  @override
  String get description => 'Bordereaux de règlement reçus des compagnies : ventilation sur leurs factures, AIB, frais bancaires et reste à ventiler.';

  @override
  String get regle =>
      'Un règlement global se ventile sur les factures de la compagnie qui paie, chacune dans la limite de ce qu’elle a accordé. Le taux d’AIB se saisit à chaque facture (aucun taux proposé). Ce qui n’est affecté à aucune facture reste « à ventiler » au compte d’attente, puis se ventile plus tard. Chaque écriture naît en brouillon, équilibrée.';

  static num _lu(Object? v) => num.tryParse('${v ?? ''}'.trim().replaceAll(',', '.').replaceAll(RegExp(r'[\s  ]'), '')) ?? 0;

  static void _refus(BuildContext ctx, String titre, ({String code, String motif, String geste}) r) =>
      ToastsSigh.afficher(ctx, '$titre (${r.code}).', type: TypeToast.erreur, detail: '${r.motif} ${r.geste}', duree: const Duration(seconds: 12));

  void _choisirCompagnie(BuildContext ctx, ContexteEcran c) {
    final assureurs = actives(c, 'assureurs');
    final ctl = ControleurFormulaire([
      ChampDef(nom: 'compagnie', libelle: 'Compagnie qui paie', type: TypeChamp.select, requis: true, sansPreselection: true, col: ColChamp.plein, options: [
        for (final a in assureurs) OptionChamp('${a['code']}', '${a['code']} — ${a['nom']}'),
      ]),
    ], const {});
    afficherModale<void>(ctx,
        titre: 'Nouveau bordereau de règlement',
        sousTitre: 'Choisir la compagnie : ses factures en attente de versement seront proposées.',
        corps: FormulaireSigh(controleur: ctl),
        pied: (fermer) => [
              BoutonSigh(libelle: 'Annuler', variante: VarianteBouton.secondaire, onPressed: fermer),
              BoutonSigh(
                  key: const Key('encaissement:continuer'),
                  libelle: 'Continuer',
                  icone: LucideIcons.arrowRight,
                  onPressed: () {
                    final v = ctl.valider();
                    if (v == null) return;
                    fermer();
                    _saisir(ctx, c, '${v['compagnie']}');
                  }),
            ]);
  }

  void _saisir(BuildContext ctx, ContexteEcran c, String code) {
    final releves = assRelevesARegler(actives(c, 'facturesMere'), code);
    final nom = assNomAssureur(code, actives(c, 'assureurs'));
    final a = compagnieDe(actives(c, 'assureurs'), code);
    final modes = assModesReglementAssureur;
    final comptes = comptesVentilation(c.magasin, c.aujourdhui);
    final ctl = ControleurFormulaire([
      const ChampDef(nom: 'date', libelle: 'Date du règlement', type: TypeChamp.date, requis: true),
      ChampDef(nom: 'mode', libelle: 'Mode', type: TypeChamp.select, requis: true, options: [for (final e in modes) OptionChamp(e.code, e.libelle)]),
      const ChampDef(nom: 'reference', libelle: 'Référence du virement ou du chèque', requis: true),
      const ChampDef(nom: 'montantRecu', libelle: 'Montant crédité en banque (FCFA)', type: TypeChamp.nombre, requis: true),
      ChampDef(
          nom: 'frais',
          libelle: 'Frais bancaires retenus (FCFA)',
          type: TypeChamp.nombre,
          aide: 'Compte ${comptes.frais.isEmpty ? 'non réglé' : comptes.frais} — adopté par la Direction, à contresigner par le comptable.'),
      const ChampDef.section('Ventilation sur les factures de la compagnie'),
      for (final r in releves) ...[
        ChampDef(
            nom: 'part_${r['id']}',
            libelle: '${r['numero']} — reste à recevoir ${money(assResteARecouvrer(r))}',
            type: TypeChamp.nombre,
            col: ColChamp.tiers,
            aide: () {
              final e = assEcheanceFactureCompagnie(r, a);
              return 'Créance soldée sur cette facture.${e.isEmpty ? '' : ' Échéance : ${dateDe(e)}.'}';
            }()),
        ChampDef(nom: 'aib_${r['id']}', libelle: 'Taux d’AIB (%)', type: TypeChamp.nombre, col: ColChamp.tiers, aide: 'Vide : sans AIB. Aucun taux proposé.'),
        ChampDef(nom: 'sens_${r['id']}', libelle: 'Qui porte l’AIB', type: TypeChamp.select, col: ColChamp.tiers, options: const [
          OptionChamp(assAibRetenuParCompagnie, 'Retenue par l’assureur (AIB subi)'),
          OptionChamp(assAibAjouteParClinique, 'Ajoutée par la clinique'),
        ]),
      ],
    ], {
      'date': iso(c.aujourdhui),
      'mode': modes.isEmpty ? '' : modes.first.code,
      for (final r in releves) 'sens_${r['id']}': assAibRetenuParCompagnie,
    });
    afficherModale<void>(ctx,
        titre: 'Bordereau de règlement — $nom',
        sousTitre: releves.isEmpty
            ? 'Aucune facture validée de $nom n’attend de versement : tout le montant restera à ventiler (compte ${comptes.attente.isEmpty ? 'non réglé' : comptes.attente}, adopté par la Direction, à contresigner par le comptable).'
            : '${releves.length} facture(s) attendent un versement. Ce qui n’est affecté à aucune facture reste à ventiler (compte ${comptes.attente.isEmpty ? 'non réglé' : comptes.attente}, adopté par la Direction, à contresigner par le comptable).',
        taille: TailleModale.xl,
        corps: FormulaireSigh(controleur: ctl),
        pied: (fermer) => [
              BoutonSigh(libelle: 'Annuler', variante: VarianteBouton.secondaire, onPressed: fermer),
              if (releves.isNotEmpty)
                BoutonSigh(
                    key: const Key('encaissement:repartir'),
                    libelle: 'Proposer : du plus ancien au plus récent',
                    icone: LucideIcons.listOrdered,
                    variante: VarianteBouton.secondaire,
                    onPressed: () {
                      final r = assRepartirVirement(actives(c, 'facturesMere'), code, _lu(ctl['montantRecu']) + _lu(ctl['frais']));
                      for (final p in r.parts) {
                        ctl.poser('part_${p.mere['id']}', p.part > 0 ? '${p.part.round()}' : '');
                      }
                    }),
              BoutonSigh(
                  key: const Key('encaissement:enregistrer'),
                  libelle: 'Enregistrer et ventiler',
                  icone: LucideIcons.check,
                  onPressed: () {
                    final v = ctl.valider();
                    if (v == null) return;
                    final res = ventilerReglementAssureur(c.magasin,
                        compagnieCode: code,
                        maintenant: c.aujourdhui,
                        date: '${v['date']}',
                        mode: v['mode'],
                        reference: '${v['reference'] ?? ''}',
                        montantRecu: _lu(v['montantRecu']),
                        fraisBancaires: _lu(v['frais']),
                        parts: [
                          for (final r in releves)
                            if (_lu(v['part_${r['id']}']) > 0) {'mereId': r['id'], 'montant': _lu(v['part_${r['id']}']), 'aibTaux': '${v['aib_${r['id']}'] ?? ''}'.trim(), 'aibSens': v['sens_${r['id']}']}
                        ],
                        auteur: acteur(c).nom);
                    if (!res.ok) {
                      _refus(ctx, 'Bordereau refusé', res.refus!);
                      return;
                    }
                    fermer();
                    final reste = assResteAVentiler(res.fiche!);
                    ToastsSigh.afficher(ctx, 'Bordereau ${res.fiche!['reference']} enregistré.',
                        type: reste > 0 ? TypeToast.attention : TypeToast.succes,
                        detail: '${money(res.fiche!['totalImpute'])} imputés${reste > 0 ? ', ${money(reste)} restent à ventiler' : ''}. Écritures en brouillon.',
                        annuler: res.annuler,
                        messageAnnulation: 'Bordereau annulé.');
                  }),
            ]);
  }

  void _ventilerReste(BuildContext ctx, ContexteEcran c, Fiche b) {
    final releves = assRelevesARegler(actives(c, 'facturesMere'), '${b['compagnieCode']}');
    if (releves.isEmpty) {
      ToastsSigh.afficher(ctx, 'Aucune facture de ${b['compagnie']} n’attend de versement : le reste attend une facture.', type: TypeToast.attention);
      return;
    }
    final reste = assResteAVentiler(b);
    final ctl = ControleurFormulaire([
      ChampDef(nom: 'mere', libelle: 'Facture', type: TypeChamp.select, requis: true, col: ColChamp.plein, options: [
        for (final r in releves) OptionChamp('${r['id']}', '${r['numero']} — reste à recevoir ${money(assResteARecouvrer(r))}'),
      ]),
      const ChampDef(nom: 'montant', libelle: 'Créance soldée (FCFA)', type: TypeChamp.nombre, requis: true),
      const ChampDef(nom: 'aib', libelle: 'Taux d’AIB retenue par l’assureur (%)', type: TypeChamp.nombre, aide: 'Vide : sans AIB.'),
    ], {
      'montant': '${reste.round()}'
    });
    afficherModale<void>(ctx,
        titre: 'Ventiler le reste — ${b['reference']}',
        sousTitre: '${b['compagnie']} : ${money(reste)} restent à ventiler.',
        corps: FormulaireSigh(controleur: ctl),
        pied: (fermer) => [
              BoutonSigh(libelle: 'Annuler', variante: VarianteBouton.secondaire, onPressed: fermer),
              BoutonSigh(
                  key: const Key('encaissement:ventiler-reste'),
                  libelle: 'Ventiler',
                  icone: LucideIcons.check,
                  onPressed: () {
                    final v = ctl.valider();
                    if (v == null) return;
                    final aib = '${v['aib'] ?? ''}'.trim();
                    final res = ventilerResteAssureur(c.magasin, '${b['id']}', '${v['mere']}',
                        maintenant: c.aujourdhui, montant: _lu(v['montant']), aibTaux: aib.isEmpty ? null : aib, auteur: acteur(c).nom);
                    if (!res.ok) {
                      _refus(ctx, 'Ventilation refusée', res.refus!);
                      return;
                    }
                    fermer();
                    ToastsSigh.afficher(ctx, 'Reste ventilé.', type: TypeToast.succes, annuler: res.annuler, messageAnnulation: 'Ventilation annulée.');
                  }),
            ]);
  }

  @override
  List<Widget> actionsEntete(BuildContext context) {
    final c = ContexteEcran.of(context);
    return [
      if (c.droit.editer)
        BoutonSigh(key: const Key('encaissement:nouveau'), libelle: 'Nouveau bordereau de règlement', icone: LucideIcons.plus, onPressed: () => _choisirCompagnie(context, c)),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final c = ContexteEcran.of(context);
    return ListenableBuilder(
        listenable: ecoute(c, [assColBordereauxReglement, 'facturesMere', 'assureurs', 'parametres']),
        builder: (context, _) {
          final rows = [for (final b in actives(c, assColBordereauxReglement)) {...b, 'reste': assResteAVentiler(b), 'factures': [for (final p in (b['parts'] as List? ?? const [])) (p as Map)['mereNumero']].join(', ')}];
          double som(String k) => rows.fold(0.0, (a, r) => a + n(r[k]));
          final comptes = comptesVentilation(c.magasin, c.aujourdhui);
          return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            KpiGrilleSigh(kpis: [
              KpiSigh(libelle: 'Reçu en banque', valeur: money(som('montantRecu')), indice: '${rows.length} bordereau(x)', icone: LucideIcons.landmark, ton: TonSigh.info),
              KpiSigh(libelle: 'Créances soldées', valeur: money(som('totalImpute')), indice: 'ventilées sur les factures', icone: LucideIcons.checkCheck, ton: TonSigh.succes),
              KpiSigh(libelle: 'Frais bancaires', valeur: money(som('fraisBancaires')), icone: LucideIcons.receipt, ton: TonSigh.neutre),
              KpiSigh(libelle: 'Reste à ventiler', valeur: money(som('reste')), indice: 'compte d’attente', icone: LucideIcons.hourglass, ton: som('reste') > 0 ? TonSigh.attention : TonSigh.neutre),
            ]),
            const SizedBox(height: 8),
            Text(
                'Comptes adoptés par la Direction, à contresigner par le comptable : frais bancaires ${comptes.frais.isEmpty ? 'non réglé' : comptes.frais} ; reste à ventiler ${comptes.attente.isEmpty ? 'non réglé' : comptes.attente}. Réglables aux Paramètres (Assurances et créances).',
                key: const Key('encaissement:comptes-proposes'),
                style: const TextStyle(color: JetonsShell.slate500, fontSize: 11)),
            const SizedBox(height: 16),
            TableauSigh(
              key: const Key('encaissement:tableau'),
              titre: 'Bordereaux de règlement reçus',
              lignes: rows,
              taillePage: 15,
              nomExport: 'bordereaux-reglement-assureurs',
              proposerImport: false,
              triInitial: 'date',
              sensInitial: 'desc',
              messageVide: 'Aucun bordereau de règlement enregistré.',
              indiceVide: '« Nouveau bordereau de règlement » : la compagnie, le montant reçu, les frais, puis la ventilation sur ses factures.',
              filtres: [
                FiltreTableau(nom: 'compagnieCode', libelle: 'Compagnie', options: [for (final a in actives(c, 'assureurs')) OptionChamp('${a['code']}', '${a['nom']}')]),
                FiltreTableau(nom: 'aVentiler', libelle: 'Reste à ventiler', options: const [OptionChamp('oui', 'Avec un reste')], correspond: (r, v) => v != 'oui' || n(r['reste']) > 0),
              ],
              colonnes: [
                ColonneTableau(cle: 'date', libelle: 'Date', sansCoupure: true, texte: (r) => dateDe(r['date'])),
                const ColonneTableau(cle: 'compagnie', libelle: 'Compagnie'),
                ColonneTableau(cle: 'reference', libelle: 'Référence', texte: (r) => '${r['reference']}', rendu: (_, r) => monoTexte(r['reference'])),
                ColonneTableau(cle: 'modeLibelle', libelle: 'Mode', texte: (r) => '${r['modeLibelle'] ?? r['mode']}'),
                ColonneTableau(cle: 'montantRecu', libelle: 'Reçu', droite: true, texte: (r) => m(r['montantRecu'])),
                ColonneTableau(cle: 'fraisBancaires', libelle: 'Frais', droite: true, texte: (r) => m(r['fraisBancaires'])),
                ColonneTableau(cle: 'totalImpute', libelle: 'Créances soldées', droite: true, texte: (r) => m(r['totalImpute'])),
                ColonneTableau(cle: 'reste', libelle: 'Reste à ventiler', droite: true, texte: (r) => m(r['reste']), rendu: (_, r) => n(r['reste']) > 0 ? montantFort(n(r['reste'])) : tiret()),
                ColonneTableau(cle: 'factures', libelle: 'Factures', texte: (r) => '${r['factures']}'),
              ],
              actionsLigne: (ctx, r) => [
                if (c.droit.editer && n(r['reste']) > 0)
                  BoutonIcone(key: Key('encaissement:reste:${r['id']}'), icone: LucideIcons.split, libelle: 'Ventiler le reste', onPressed: () => _ventilerReste(ctx, c, r)),
              ],
            ),
          ]);
        });
  }
}
