import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sigh_domaine/sigh_domaine.dart';

import '../../donnees/magasin.dart';
import '../../kit/kit.dart';
import '../../shell/contexte_ecran.dart';
import 'cpa_commun.dart';

/// LE RÉFÉRENTIEL COMPTABLE SYSCOHADA (Direction, 07/12/2026, non signé par le comptable), onglet du plan comptable : les comptes PAR RÔLE en vigueur et leur défaut, la
/// correspondance mode → compte de trésorerie, les comptes absents du plan (créés par un geste, jamais en silence), l'état de concordance des créances d'assurance écrites
/// avant le référentiel, et la remise en banque des chèques et de la télécollecte du TPE. Tout compte est un paramètre daté (Paramètres › Comptabilité et recouvrement),
/// affiché « à valider par le comptable ». Les commandes d'écriture sont ABSENTES sans le droit d'éditer.
class BlocReferentielSyscohada extends StatelessWidget {
  const BlocReferentielSyscohada({super.key});

  static Fiche _ligneMode(MapEntry<String, String> e, Set<String> plan) => {'mode': e.key == '*' ? 'Autres modes (*)' : e.key, 'compte': e.value, 'auPlan': plan.contains(e.value)};

  void _creerComptes(BuildContext ctx, ContexteEcran c, List<Fiche> absents) {
    final col = c.magasin.collection('comptes');
    final annulations = <VoidCallback>[];
    try {
      for (final a in absents) {
        annulations.add(col.inserer({...a, 'statut': 'actif'}, prefixe: 'CPT').annuler);
      }
    } on EcritureRefusee catch (e) {
      for (final u in annulations.reversed) {
        u();
      }
      ToastsSigh.afficher(ctx, 'Comptes non créés.', type: TypeToast.erreur, detail: e.motif);
      return;
    }
    c.magasin.journaliser('Comptes du référentiel SYSCOHADA créés au plan', 'M12', 'Compte', 'referentiel-syscohada', null, {'comptes': [for (final a in absents) a['num']]});
    ToastsSigh.afficher(ctx, '${absents.length} compte(s) créé(s) au plan.', type: TypeToast.succes, detail: cpaMentionAValiderComptable, annuler: () {
      for (final u in annulations.reversed) {
        u();
      }
    });
  }

  void _poser(BuildContext ctx, ContexteEcran c, List<Fiche> Function() lignes, String quoi) {
    final ecr = c.magasin.collection('ecritures');
    final poses = <({Fiche fiche, VoidCallback annuler})>[];
    try {
      for (final l in lignes()) {
        poses.add(ecr.inserer(l, prefixe: 'ECR'));
      }
    } on CpaRefus catch (r) {
      ToastsSigh.afficher(ctx, '$quoi : écriture refusée.', type: TypeToast.erreur, detail: r.toString());
      return;
    } on EcritureRefusee catch (r) {
      for (final p in poses.reversed) {
        p.annuler();
      }
      ToastsSigh.afficher(ctx, '$quoi : écriture refusée.', type: TypeToast.erreur, detail: r.motif);
      return;
    }
    final numero = poses.isEmpty ? '' : '${poses.first.fiche['numero']}';
    c.magasin.journaliser(quoi, 'M12', 'Ecriture', numero, null, {'lignes': poses.length});
    ToastsSigh.afficher(ctx, '$quoi : pièce $numero en brouillon.', type: TypeToast.succes, detail: 'À relire puis valider. $cpaMentionAValiderComptable', annuler: () {
      for (final p in poses.reversed) {
        p.annuler();
      }
    });
  }

  void _remise(BuildContext ctx, ContexteEcran c, String mode) {
    final tpe = mode == 'tpe';
    final f = ControleurFormulaire([
      const ChampDef(nom: 'date', libelle: 'Date de la remise', type: TypeChamp.date, requis: true),
      ChampDef(
          nom: 'montant',
          libelle: tpe ? 'Montant télécollecté (FCFA)' : 'Total du bordereau de remise (FCFA)',
          type: TypeChamp.nombre,
          requis: true,
          valider: (v, _) => (double.tryParse('$v') ?? 0) < 1 ? 'La valeur minimale est 1.' : null),
      if (tpe) const ChampDef(nom: 'commission', libelle: 'Commission retenue (FCFA)', type: TypeChamp.nombre),
      const ChampDef(nom: 'reference', libelle: 'Référence (bordereau, relevé)', requis: true),
    ], {'date': iso(c.aujourdhui), if (tpe) 'commission': '0'});
    afficherModale<void>(ctx,
        titre: tpe ? 'Télécollecte du TPE' : 'Remise de chèques en banque',
        sousTitre: tpe ? 'Cartes à encaisser (515) → banque (521), commission en 631' : 'Chèques à encaisser (513) → banque (521)',
        corps: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          FormulaireSigh(controleur: f),
          const SizedBox(height: 12),
          const NoteSigh(cpaMentionAValiderComptable, ton: TonSigh.attention, icone: LucideIcons.triangleAlert),
        ]),
        pied: (fermer) => [
              BoutonSigh(libelle: 'Annuler', variante: VarianteBouton.secondaire, onPressed: fermer),
              BoutonSigh(
                  key: const Key('syscohada:remise-confirmer'),
                  libelle: 'Passer l’écriture',
                  icone: LucideIcons.check,
                  onPressed: () {
                    final v = f.valider();
                    if (v == null) return;
                    fermer();
                    _poser(
                        ctx,
                        c,
                        () => cpaEcrituresRemiseEnBanque(
                            mode: mode,
                            montant: num.parse('${v['montant']}'),
                            commission: num.tryParse('${v['commission'] ?? 0}') ?? 0,
                            date: '${v['date']}',
                            reference: '${v['reference']}',
                            toutes: c.magasin.collection('ecritures').toutes,
                            exercices: c.magasin.collection('exercices').toutes,
                            comptes: c.magasin.collection('comptes').actives),
                        tpe ? 'Télécollecte du TPE' : 'Remise de chèques en banque');
                  }),
            ]);
  }

  @override
  Widget build(BuildContext context) {
    final c = ContexteEcran.of(context);
    return ListenableBuilder(
      listenable: ecouteCompta(c),
      builder: (context, _) {
        final ref = CpaComptesSyscohada.enVigueur();
        final table = cpaComptesTresorerieEnVigueur();
        final plan = c.magasin.collection('comptes').actives;
        final nums = {for (final x in plan) '${x['num']}'};
        final absents = cpaComptesAbsentsDuPlan(plan, comptes: ref, comptesParMode: table);
        final conc = cpaConcordanceCreancesCompagnie(c.magasin.collection('ecritures').actives, comptes: ref);
        final editer = c.droit.editer;
        Widget auPlan(Object? v) => v == true ? const BadgeSigh('Au plan', ton: TonSigh.succes) : const BadgeSigh('À créer', ton: TonSigh.attention);
        return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          const NoteSigh(
              '$cpaMentionAValiderComptable Chaque compte se règle aux Paramètres (« Comptabilité et recouvrement ») par une version datée ; les écritures déjà passées gardent leur compte. '
              'Une écriture validée est intangible : elle se corrige par contre-passation.',
              ton: TonSigh.attention,
              icone: LucideIcons.triangleAlert),
          const SizedBox(height: 16),
          CarteSigh(
              titre: 'Comptes par rôle',
              sansRemplissage: true,
              child: MiniTableauSigh(colonnes: [
                ColonneMini('Rôle', (x) => '${x['role']}'),
                ColonneMini('Compte en vigueur', (x) => '${x['compte']}', rendu: (x) => Text('${x['compte']}', style: mono)),
                ColonneMini('Défaut', (x) => '${x['graine']}', rendu: (x) => Text('${x['graine']}', style: mono)),
                ColonneMini('Plan', (x) => x['auPlan'] == true ? 'Au plan' : 'À créer', rendu: (x) => auPlan(x['auPlan'])),
              ], lignes: [
                for (final r in cpaRolesSyscohada)
                  {'role': r.role, 'compte': cpaCompteDuRole(ref, r.cle), 'graine': r.graine, 'auPlan': nums.contains(cpaCompteDuRole(ref, r.cle))}
              ])),
          const SizedBox(height: 16),
          CarteSigh(
              titre: 'Compte de trésorerie par mode de règlement',
              sansRemplissage: true,
              child: MiniTableauSigh(colonnes: [
                ColonneMini('Mode ou opérateur', (x) => '${x['mode']}'),
                ColonneMini('Compte', (x) => '${x['compte']}', rendu: (x) => Text('${x['compte']}', style: mono)),
                ColonneMini('Plan', (x) => x['auPlan'] == true ? 'Au plan' : 'À créer', rendu: (x) => auPlan(x['auPlan'])),
              ], lignes: [
                for (final e in cpaLireComptesTresorerieParMode(table).entries) _ligneMode(e, nums)
              ])),
          if (absents.isNotEmpty) ...[
            const SizedBox(height: 16),
            NoteSigh(
                '${absents.length} compte(s) du référentiel manquent au plan : ${[for (final a in absents) a['num']].join(', ')}. Une écriture sur un compte absent n’a pas d’intitulé au plan.',
                ton: TonSigh.attention,
                icone: LucideIcons.listPlus),
            if (editer)
              Align(
                  alignment: Alignment.centerLeft,
                  child: BoutonSigh(
                      key: const Key('syscohada:creer-comptes'),
                      libelle: 'Créer les comptes absents du plan',
                      icone: LucideIcons.listPlus,
                      taille: TailleBouton.sm,
                      onPressed: () => _creerComptes(context, c, absents))),
          ],
          const SizedBox(height: 16),
          CarteSigh(
              titre: 'Concordance des créances d’assurance',
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                DescListeSigh([
                  ('Part assurée écrite avant le 07/12/2026 au compte ${ref.creancePatient}', m(conc.soldeAncien)),
                  ('Lignes anciennes', '${conc.lignesAnciennes}'),
                  ('Solde du compte de la compagnie (${ref.creanceCompagnie})', m(conc.soldeCompagnie)),
                ]),
                const SizedBox(height: 8),
                const NoteSigh('Rien n’est réécrit : les écritures passées gardent leur compte. Le comptable décide du reclassement du solde ancien vers le compte de la compagnie (pièce OD en brouillon).'),
                if (editer && conc.soldeAncien.round() != 0) ...[
                  const SizedBox(height: 8),
                  Align(
                      alignment: Alignment.centerLeft,
                      child: BoutonSigh(
                          key: const Key('syscohada:reclasser'),
                          libelle: 'Passer le reclassement (brouillon)',
                          icone: LucideIcons.arrowRightLeft,
                          taille: TailleBouton.sm,
                          variante: VarianteBouton.secondaire,
                          onPressed: () async {
                            final ok = await confirmerSigh(context,
                                titre: 'Reclasser ${m(conc.soldeAncien)} ?',
                                message: 'Débit ${ref.creanceCompagnie}, crédit ${ref.creancePatient}, au ${dateFR(c.aujourdhui)}. La pièce naît en brouillon : le comptable la relit puis la valide.',
                                libelleOk: 'Reclasser');
                            if (!ok || !context.mounted) return;
                            _poser(
                                context,
                                c,
                                () => cpaEcrituresReclassementCreancesAnciennes(
                                    montant: conc.soldeAncien.round(), date: iso(c.aujourdhui), toutes: c.magasin.collection('ecritures').toutes, exercices: c.magasin.collection('exercices').toutes, comptes: ref),
                                'Reclassement des créances d’assurance');
                          })),
                ],
              ])),
          if (editer) ...[
            const SizedBox(height: 16),
            CarteSigh(
                titre: 'Remise en banque',
                child: Wrap(spacing: 8, runSpacing: 8, children: [
                  BoutonSigh(
                      key: const Key('syscohada:remise-cheques'),
                      libelle: 'Remise de chèques',
                      icone: LucideIcons.landmark,
                      taille: TailleBouton.sm,
                      variante: VarianteBouton.secondaire,
                      onPressed: () => _remise(context, c, 'cheque')),
                  BoutonSigh(
                      key: const Key('syscohada:telecollecte'),
                      libelle: 'Télécollecte du TPE',
                      icone: LucideIcons.creditCard,
                      taille: TailleBouton.sm,
                      variante: VarianteBouton.secondaire,
                      onPressed: () => _remise(context, c, 'tpe')),
                ])),
          ],
        ]);
      },
    );
  }
}
