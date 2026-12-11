import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sigh_domaine/sigh_domaine.dart';

import '../../donnees/magasin.dart';
import '../../donnees/parametres_aib.dart';
import '../../kit/kit.dart';
import '../../shell/contexte_ecran.dart';
import '../../impression/apercu.dart';
import '../../impression/piece.dart';
import '../cfg/cfg_parametres.dart' show PanneauParametres;
import '../pil/filtres_tableau_bord.dart';
import 'cpc_commun.dart';

/// `m12-aib` — « Acompte sur impôt (AIB) ».
///
/// LE TAUX SE SAISIT (décision du 01/12/2026) : plus de barème par situation de l'acheteur, plus de taux semé (ni 1 %, ni 3 %, ni 5 %), plus de validation ni d'arrêt.
/// L'AIB ne s'applique qu'à trois opérations, et jamais à un patient (interne ou externe), à qui l'on ne demande ni IFU ni AIB :
/// * le PAIEMENT DES SALAIRES : le taux général des salaires (réglé ici) s'applique d'office à chaque bulletin, et se modifie sur le bulletin d'un agent ;
/// * le PAIEMENT DES PRESTATIONS DE SERVICE EXTERNES : le taux général des prestations (réglé ici) est proposé à chaque retenue (factures fournisseurs), modifiable ;
/// * le RÈGLEMENT DES PARTS ASSURÉES : l'agent saisit le taux à chaque facture à un assureur, et dit si la clinique l'ajoute ou si l'assureur la retient.
/// Les deux taux généraux sont des paramètres DATÉS (une version de plus à une date d'effet, le passé ne se réécrit pas), décimaux, 0 tant qu'ils ne sont pas réglés.
///
/// Le REGISTRE de l'AIB (06/12/2026) réunit tous les flux au taux SAISI de chaque opération : à reverser (retenues sur prestations et sur salaires, AIB ajouté à une
/// facture à un tiers payeur) et déductible (AIB facturé par un fournisseur, AIB retenu par un assureur). Il se filtre par mois, type, tiers ou IFU et taux, s'imprime
/// en état déclaratif mensuel et en attestation individuelle de retenue, et le paiement à l'État se comptabilise par une pièce équilibrée.
class EcranAib extends StatelessWidget with EcranMaquette {
  const EcranAib({super.key, this.estMere = true});

  /// Un poste qui tient sa configuration (la mère, ou un poste autonome) règle les taux ; un fileul les lit.
  final bool estMere;

  @override
  String get titre => 'Acompte sur impôt (AIB)';

  @override
  String get description => 'Taux de l’AIB saisis par la clinique (salaires, prestations de service) et registres de l’AIB retenu et subi.';

  @override
  Widget build(BuildContext context) {
    final c = ContexteEcran.of(context);
    return ListenableBuilder(
      listenable: c.magasin.collection(parCollectionParametres),
      builder: (context, _) {
        final fiches = c.magasin.collection(parCollectionParametres).toutes;
        final jour = isoJour(c.aujourdhui);
        final salaires = aibTauxGeneralA(fiches, aibCleTauxSalaires, jour);
        final prestations = aibTauxGeneralA(fiches, aibCleTauxPrestations, jour);
        final assurances = aibTauxGeneralA(fiches, aibCleTauxAssurances, jour);
        return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          NoteSigh(
              'Taux en vigueur au ${dateFR(c.aujourdhui)} : salaires ${aibLibelleTaux(salaires)}, prestations de service ${aibLibelleTaux(prestations)}, parts assurées ${aibLibelleTaux(assurances)}. '
              'Les patients, internes comme externes, ne paient jamais d’AIB et aucun IFU ne leur est demandé. Chaque taux se modifie à l’opération.',
              key: const Key('aib:m12:en-vigueur'),
              ton: TonSigh.info,
              icone: LucideIcons.percent),
          const SizedBox(height: 12),
          CarteSigh(
              titre: 'Taux généraux de l’AIB',
              child: PanneauParametres(c: c, estMere: estMere, seulementCles: const {aibCleTauxSalaires, aibCleTauxPrestations, aibCleTauxAssurances})),
          const SizedBox(height: 16),
          _RegistresAib(c),
        ]);
      },
    );
  }
}

/// Le REGISTRE de l'AIB : tous les flux, filtrés, puis l'IMPUTATION sur l'impôt sur les bénéfices INDIQUÉE en lecture (jamais écrite).
class _RegistresAib extends StatelessWidget {
  const _RegistresAib(this.c);
  final ContexteEcran c;

  static const _colonnesEtat = <(String, String)>[('date', 'Date'), ('flux', 'Opération'), ('tiers', 'Tiers'), ('ifu', 'IFU'), ('reference', 'Référence')];

  static TableauEtat _tableau(List<Fiche> lignes) => TableauEtat(colonnes: [
        for (final k in _colonnesEtat) ColonneEtat(libelle: k.$2, valeur: (r) => k.$1 == 'date' ? dateDe(r['date']) : '${r[k.$1] ?? ''}'),
        ColonneEtat(libelle: 'Base', droite: true, valeur: (r) => r['base'] == null ? '' : money(r['base'], avecDevise: false)),
        ColonneEtat(libelle: 'Taux saisi', droite: true, valeur: (r) => r['taux'] == null ? '' : aibLibelleTaux(aibLireTaux(r['taux']) ?? 0)),
        ColonneEtat(libelle: 'AIB', droite: true, valeur: (r) => money(r['montant'], avecDevise: false), somme: (r) => (r['montant'] as num?) ?? 0),
      ], lignes: lignes);

  /// L'état déclaratif mensuel : les deux totaux sont imprimés séparément (la compensation relève de la déclaration).
  void _etatMensuel(BuildContext ctx, List<Fiche> registre, String mois, CpdComptesAib comptes) {
    if (mois.isEmpty) {
      ToastsSigh.afficher(ctx, 'AIB_ETAT_MOIS_REQUIS : choisir un mois.', type: TypeToast.erreur, detail: 'Poser le filtre « Mois », puis relancer l’état déclaratif.');
      return;
    }
    final e = cpaEtatAibMensuel(registre, mois);
    afficherApercu(
        ctx,
        pieceM9(c,
            titre: 'État déclaratif mensuel de l’AIB',
            sousTitre: 'Mois $mois',
            cartouche: [
              ('AIB à reverser', money(e.totalAReverser)),
              ('Compte de l’AIB retenu', comptes.retenu),
              ('AIB déductible (subi)', money(e.totalDeductible)),
              ('Compte de l’AIB subi', comptes.subi),
              ('Déjà reversé pour ce mois', money(cpaAibDejaReverse(c.magasin.collection('ecritures').actives, mois))),
            ],
            blocs: [
              const BlocTexte('AIB à reverser (retenues opérées et AIB ajouté aux factures)', gras: true),
              BlocTableau(_tableau(e.aReverser)),
              const BlocTexte('AIB déductible (AIB subi : facturé par les fournisseurs, retenu par les assureurs)', gras: true),
              BlocTableau(_tableau(e.deductible)),
              const BlocTexte('Les taux sont ceux saisis à chaque opération. Les deux totaux sont présentés séparément : leur compensation relève de la déclaration.', italique: true),
            ],
            signatures: [signComptable, signDafCompta]));
  }

  /// L'attestation individuelle de retenue : le tiers se choisit parmi ceux qui portent une retenue.
  void _attestation(BuildContext ctx, List<Fiche> registre) {
    final tiers = {for (final l in registre) if (l['type'] == cpaAibAReverser && '${l['tiers']}'.isNotEmpty) '${l['tiers']}'}.toList()..sort();
    if (tiers.isEmpty) {
      ToastsSigh.afficher(ctx, 'AIB_ATTESTATION_SANS_RETENUE : aucune retenue n’est enregistrée.', type: TypeToast.erreur, detail: 'Une attestation se délivre à un tiers sur lequel la clinique a retenu l’AIB.');
      return;
    }
    final f = ControleurFormulaire([
      ChampDef(nom: 'tiers', libelle: 'Tiers', type: TypeChamp.select, requis: true, col: ColChamp.plein, options: [for (final t in tiers) OptionChamp(t, t)]),
    ]);
    final annee = exerciceChoisi(c);
    afficherModale<void>(ctx,
        titre: 'Attestation individuelle de retenue',
        sousTitre: 'Exercice $annee',
        corps: FormulaireSigh(controleur: f),
        pied: (fermer) => [
              BoutonSigh(libelle: 'Annuler', variante: VarianteBouton.secondaire, onPressed: fermer),
              BoutonSigh(
                  libelle: 'Imprimer l’attestation',
                  icone: LucideIcons.printer,
                  onPressed: () {
                    final v = f.valider();
                    if (v == null) return;
                    final lignes = cpaAttestationRetenueAib(registre, '${v['tiers']}', exercice: annee);
                    fermer();
                    afficherApercu(
                        ctx,
                        pieceM9(c,
                            titre: 'Attestation de retenue de l’AIB',
                            sousTitre: '${v['tiers']} — exercice $annee',
                            cartouche: [
                              ('Tiers', '${v['tiers']}'),
                              ('IFU', lignes.map((l) => '${l['ifu']}').firstWhere((x) => x.isNotEmpty, orElse: () => 'Non renseigné')),
                              ('Retenues', nombre(lignes.length)),
                              ('Total retenu', money(lignes.fold<num>(0, (a, l) => a + ((l['montant'] as num?) ?? 0)))),
                            ],
                            tableaux: [_tableau(lignes)],
                            blocs: const [BlocTexte('La clinique atteste avoir retenu l’acompte sur impôt ci-dessus sur les sommes dues au tiers désigné.', italique: true)],
                            signatures: [signComptable, signDafCompta]));
                  }),
            ]);
  }

  /// Le paiement de l'AIB à l'État : une pièce équilibrée en brouillon (débit AIB retenu, crédit trésorerie).
  void _payer(BuildContext ctx, List<Fiche> registre, String moisFiltre, CpdComptesAib comptes) {
    final ecr = c.magasin.collection('ecritures');
    final mois = {for (final l in registre) if (l['type'] == cpaAibAReverser) '${l['mois']}'}.toList()..sort((a, b) => b.compareTo(a));
    final tresorerie = trierPar([for (final x in c.magasin.collection('comptes').actives) if ('${x['classe']}' == '5') x], (x) => x['num']);
    num du(String m) => cpaEtatAibMensuel(registre, m).totalAReverser - cpaAibDejaReverse(ecr.actives, m);
    final m0 = moisFiltre.isNotEmpty ? moisFiltre : (mois.isEmpty ? '' : mois.first);
    final f = ControleurFormulaire([
      ChampDef(nom: 'mois', libelle: 'Mois reversé', type: TypeChamp.select, requis: true, options: [for (final x in mois) OptionChamp(x, x)]),
      const ChampDef(nom: 'montant', libelle: 'Montant payé à l’État', type: TypeChamp.nombre, requis: true),
      const ChampDef(nom: 'date', libelle: 'Date du paiement', type: TypeChamp.date, requis: true),
      ChampDef(
          nom: 'compteTresorerie',
          libelle: 'Compte de trésorerie du paiement',
          type: TypeChamp.select,
          requis: true,
          options: [for (final x in tresorerie) OptionChamp('${x['num']}', '${x['num']} — ${x['libelle']}')]),
      const ChampDef(nom: 'reference', libelle: 'Référence de la quittance', col: ColChamp.plein),
    ], {
      'mois': m0,
      if (m0.isNotEmpty && du(m0) > 0) 'montant': du(m0),
      'date': isoJour(c.aujourdhui),
    });
    afficherModale<void>(ctx,
        titre: 'Comptabiliser le paiement de l’AIB',
        sousTitre: 'Débit du compte ${comptes.retenu} (AIB retenu), crédit du compte de trésorerie',
        corps: FormulaireSigh(controleur: f),
        pied: (fermer) => [
              BoutonSigh(libelle: 'Annuler', variante: VarianteBouton.secondaire, onPressed: fermer),
              BoutonSigh(
                  libelle: 'Écrire la pièce',
                  icone: LucideIcons.check,
                  onPressed: () {
                    final v = f.valider();
                    if (v == null) return;
                    try {
                      final lignes = cpaEcrituresReversementAib(
                          mois: '${v['mois']}',
                          montant: num.tryParse('${v['montant']}'.replaceAll(',', '.')) ?? 0,
                          date: '${v['date']}',
                          compteRetenu: comptes.retenu,
                          compteTresorerie: '${v['compteTresorerie']}',
                          toutes: ecr.toutes,
                          exercices: c.magasin.collection('exercices').toutes,
                          comptes: c.magasin.collection('comptes').actives,
                          reference: '${v['reference'] ?? ''}');
                      final poses = [for (final l in lignes) ecr.inserer(l, prefixe: 'ECR')];
                      c.magasin.journaliser('Paiement de l’AIB comptabilisé', 'M12', 'Ecriture', '${lignes.first['numero']}', null, {'mois': v['mois'], 'montant': lignes.first['debit']});
                      fermer();
                      ToastsSigh.afficher(ctx, 'Pièce ${lignes.first['numero']} écrite en brouillon.', type: TypeToast.succes, detail: 'À relire et valider dans « Écritures comptables ».', annuler: () {
                        for (final x in poses) {
                          x.annuler();
                        }
                      });
                    } on CpaRefus catch (r) {
                      ToastsSigh.afficher(ctx, r.message, type: TypeToast.erreur, detail: r.detail);
                    } on EcritureRefusee catch (r) {
                      ToastsSigh.afficher(ctx, 'Écriture refusée.', type: TypeToast.erreur, detail: r.motif);
                    }
                  }),
            ]);
  }

  String _ifu(String collection, Object? cle, String champCle) {
    if (cle == null || '$cle'.isEmpty) return '';
    for (final x in c.magasin.collection(collection).toutes) {
      if ('${x[champCle]}' == '$cle' || '${x['id']}' == '$cle') return '${x['ifu'] ?? ''}';
    }
    return '';
  }

  @override
  Widget build(BuildContext context) {
    final factures = c.magasin.collection('facturesFournisseurs');
    final tiers = c.magasin.collection(colFacturesTiers);
    final bulletins = c.magasin.collection('bulletins');
    List<Fiche> registre() => cpaRegistreAib(
        facturesFournisseurs: factures.actives,
        facturesTiers: tiers.actives,
        bulletins: bulletins.actives,
        ifuFournisseur: (f) => '${f['fournisseurIfu'] ?? ''}'.isNotEmpty ? '${f['fournisseurIfu']}' : _ifu('fournisseurs', f['fournisseur'], 'code'),
        ifuAgent: (b) => _ifu('personnel', b['employeId'], 'id'));
    return FiltresTableauBord(
      nom: 'registre-aib',
      titre: 'Registre de l’AIB',
      periode: false,
      ecoute: Listenable.merge([factures, tiers, bulletins, c.magasin.collection(cpaCollection), c.magasin.collection('ecritures')]),
      axes: (c) {
        final r = registre();
        return [
          tbChoix('mois', 'Mois', 'Tous les mois', tbDistincts(r, 'mois')),
          tbChoix('type', 'Type d’AIB', 'À reverser et déductible', [for (final t in cpaTypesAib) t.$1], etiquette: cpaLibelleTypeAib),
          tbTexte('tiers', 'Tiers ou IFU'),
          tbTexte('taux', 'Taux saisi (%)'),
        ];
      },
      construire: (context, fl, x) {
        final tout = registre();
        final lignes = cpaFiltrerRegistreAib(tout, mois: fl['mois'], type: fl['type'], tiers: fl['tiers'], taux: fl['taux']);
        final comptes = comptesAib(c.magasin, c.aujourdhui);
        final imputation = cpdImputationAibExercice(factures.actives, c.aujourdhui.year, comptes);
        num somme(String type) => lignes.where((l) => l['type'] == type).fold<num>(0, (a, l) => a + ((l['montant'] as num?) ?? 0));
        for (final l in lignes) {
          x.ligne('Registre de l’AIB', '${dateDe(l['date'])} — ${l['tiers']} — ${l['reference']}', money(l['montant']), serie: '${l['typeLibelle']}');
        }
        return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          KpiGrilleSigh(
              kpis: x.kpis([
            KpiSigh(libelle: 'AIB à reverser', valeur: money(somme(cpaAibAReverser)), icone: LucideIcons.landmark, ton: somme(cpaAibAReverser) > 0 ? TonSigh.attention : TonSigh.neutre, indice: 'compte ${comptes.retenu}'),
            KpiSigh(libelle: 'AIB déductible (subi)', valeur: money(somme(cpaAibDeductible)), icone: LucideIcons.landmark, ton: somme(cpaAibDeductible) > 0 ? TonSigh.info : TonSigh.neutre, indice: 'compte ${comptes.subi}'),
            KpiSigh(libelle: 'Opérations', valeur: nombre(lignes.length), icone: LucideIcons.fileText),
            if (fl['mois'].isNotEmpty)
              KpiSigh(libelle: 'Déjà reversé pour ${fl['mois']}', valeur: money(cpaAibDejaReverse(c.magasin.collection('ecritures').actives, fl['mois'])), icone: LucideIcons.circleCheckBig, ton: TonSigh.succes),
          ])),
          const SizedBox(height: 16),
          TableauSigh(
            key: const Key('aib:registre'),
            titre: 'Registre de l’AIB',
            taillePage: 10,
            nomExport: 'registre-aib',
            triInitial: 'date',
            sensInitial: 'desc',
            proposerImport: false,
            messageVide: 'Aucune opération d’AIB. Une retenue se constate depuis « Factures fournisseurs » ou le bulletin de paie, au taux saisi ; l’AIB d’une part assurée se décide sur la facture au tiers payeur.',
            lignes: lignes,
            actions: [
              BoutonSigh(key: const Key('aib:etat-mensuel'), libelle: 'État déclaratif mensuel', icone: LucideIcons.printer, taille: TailleBouton.sm, variante: VarianteBouton.secondaire, onPressed: () => _etatMensuel(context, tout, fl['mois'], comptes)),
              BoutonSigh(key: const Key('aib:attestation'), libelle: 'Attestation de retenue', icone: LucideIcons.fileBadge, taille: TailleBouton.sm, variante: VarianteBouton.secondaire, onPressed: () => _attestation(context, tout)),
              if (c.droit.editer)
                BoutonSigh(key: const Key('aib:payer'), libelle: 'Comptabiliser le paiement', icone: LucideIcons.banknote, taille: TailleBouton.sm, onPressed: () => _payer(context, tout, fl['mois'], comptes)),
            ],
            colonnes: [
              ColonneTableau(cle: 'date', libelle: 'Date', sansCoupure: true, texte: (r) => dateDe(r['date'])),
              ColonneTableau(
                  cle: 'type',
                  libelle: 'Type',
                  texte: (r) => '${r['typeLibelle']}',
                  rendu: (_, r) => BadgeSigh(r['type'] == cpaAibAReverser ? 'À reverser' : 'Déductible', ton: r['type'] == cpaAibAReverser ? TonSigh.attention : TonSigh.info)),
              const ColonneTableau(cle: 'flux', libelle: 'Opération'),
              const ColonneTableau(cle: 'tiers', libelle: 'Tiers'),
              ColonneTableau(cle: 'ifu', libelle: 'IFU', sansCoupure: true, texte: (r) => '${r['ifu']}'.isEmpty ? 'Non renseigné' : '${r['ifu']}'),
              const ColonneTableau(cle: 'reference', libelle: 'Référence', sansCoupure: true),
              ColonneTableau(cle: 'base', libelle: 'Base', droite: true, texte: (r) => r['base'] == null ? '' : money(r['base'], avecDevise: false)),
              ColonneTableau(cle: 'taux', libelle: 'Taux saisi', droite: true, texte: (r) => r['taux'] == null ? '' : aibLibelleTaux(aibLireTaux(r['taux']) ?? 0)),
              ColonneTableau(cle: 'montant', libelle: 'AIB', droite: true, texte: (r) => money(r['montant'], avecDevise: false)),
            ],
          ),
          const SizedBox(height: 12),
          KeyedSubtree(
              key: const Key('aib:imputation'),
              child: NoteSigh(
                  'Imputation sur l’impôt sur les bénéfices de ${imputation.annee} (indicative, aucune écriture d’imputation n’est passée) : AIB subi ${money(imputation.subi)} + AIB retenu ${money(imputation.retenu)} = ${money(imputation.total)}, compte d’imputation ${comptes.imputation}.${comptes.aConfirmer ? ' Comptes à confirmer par l’expert-comptable.' : ''}',
                  ton: TonSigh.info,
                  icone: LucideIcons.landmark)),
        ]);
      },
    );
  }
}
