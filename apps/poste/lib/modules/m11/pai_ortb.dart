import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sigh_domaine/sigh_domaine.dart';

import '../../core/jetons_shell.dart';
import '../../impression/apercu.dart';
import '../../kit/kit.dart';
import '../../shell/contexte_ecran.dart';
import 'pai_commun.dart';

/// `m11-ortb` — « Redevance ORTB » : DEUX redevances qui SE CUMULENT (Direction, 20/08/2026) — Radio 1 000 F, tous les salariés sans exception, en mars ;
/// Télé 3 000 F, salaire brut supérieur à 60 000 F, en juin, EN SUS. Un agent au-dessus du seuil acquitte donc 4 000 F sur l'exercice. L'écran montre,
/// agent par agent, la part radio, la part télé, ce qui est déjà prélevé et ce qui reste à prélever — la question du comptable au moment de reverser.
/// Chacune n'apparaît que sur le bulletin de son mois : les porter chaque mois majorerait les retenues de onze douzièmes.
///
/// LES PARAMÈTRES SONT DATÉS (Direction, 06/11/2026 ; E2277) : montants, mois et seuil sont lus dans la version de `ORTB-PARAMETRES` en vigueur au premier
/// du mois de paie choisi (`PaiParametresOrtb.aLaDate`), plus dans les constantes de la semence. Un seuil relevé en septembre ne touche pas le bulletin
/// de juin.
class EcranOrtb extends StatefulWidget with EcranMaquette {
  const EcranOrtb({super.key});

  @override
  String get titre => 'Redevance ORTB';

  @override
  String get description =>
      'Redevances audiovisuelles prélevées sur les salaires : catégorie Radio et catégorie Télé, mois de prélèvement et suivi de l’exercice.';

  @override
  String get regle =>
      'Deux redevances distinctes qui se cumulent : ORTB Radio, 1 000 F, tous les salariés sans exception, prélevés en mars ; ORTB Télé, 3 000 F, salaire brut supérieur à 60 000 F, prélevés en juin, en sus de la radio. Un agent au-dessus du seuil acquitte donc 4 000 F sur l’exercice. Chacune n’apparaît que sur le bulletin de son mois — les porter chaque mois majorerait les retenues de onze douzièmes.';

  @override
  State<EcranOrtb> createState() => _EtatOrtb();
}

class _EtatOrtb extends State<EcranOrtb> {
  ControleurFormulaire? _mois;

  /// Les paramètres en vigueur au premier du mois choisi, lus au magasin.
  PaiParametresOrtb _parametres(ContexteEcran c) => PaiParametresOrtb.aLaDate(DateTime(paiAnnee(c), _m + 1, 1),
      obligations: c.magasin.collection('obligationsFiscales').toutes, historique: c.magasin.collection('historiqueObligations').toutes);
  PaiRedevance _red(PaiParametresOrtb p, String id) => p.redevances.firstWhere((r) => r.id == id, orElse: () => paiRedevances.firstWhere((r) => r.id == id));

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_mois != null) return;
    _mois = selecteurMois(ContexteEcran.of(context), 'Mois de paie', optionsMoisBrut(paiAnnee(ContexteEcran.of(context))));
    _mois!.addListener(_maj);
  }

  void _maj() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _mois?.removeListener(_maj);
    _mois?.dispose();
    super.dispose();
  }

  int get _m => moisChoisi(_mois!);

  List<PaiLigneOrtbAgent> _lignes(ContexteEcran c) =>
      paiLignesOrtbAgents(c.magasin.collection('personnel').actives, paiAnnee(c), _m, entreesPaie(c.magasin), c.aujourdhui);

  static Map<String, Object?> _ligne(PaiLigneOrtbAgent r) => {
        'id': r.id,
        'matricule': r.matricule,
        'agent': r.agent,
        'poste': r.poste,
        'brut': r.brut,
        'radio': r.radio,
        'tele': r.tele,
        'categorie': r.categorie,
        'totalAnnuel': r.totalAnnuel,
        'duCeMois': r.duCeMois,
        'prelevee': r.prelevee,
        'aPrelever': r.aPrelever,
        '_r': r,
      };

  static PaiLigneOrtbAgent _r(Map<String, Object?> l) => l['_r'] as PaiLigneOrtbAgent;
  static String _mf(num v) => money(v, avecDevise: false);

  Future<void> _basculerExoneration(BuildContext ctx, ContexteEcran c, Map<String, Object?> l) async {
    final exonere = l['categorie'] == 'exonere';
    final motif = await confirmerAvecMotif(ctx,
        titre: exonere ? 'Rendre ${l['agent']} assujetti à la redevance ORTB ?' : 'Exonérer ${l['agent']} de la redevance ORTB ?',
        message: 'Le calcul des bulletins non encore générés suit ce choix ; un bulletin déjà généré garde ses montants.',
        libelleOk: exonere ? 'Rendre assujetti' : 'Exonérer');
    if (motif == null || !ctx.mounted) return;
    final champs = {'exonereOrtb': !exonere, 'motifExonerationOrtb': exonere ? null : motif};
    final annuler = c.magasin.collection('personnel').mettreAJour(l['id'], champs);
    c.magasin.journaliser(exonere ? 'Agent assujetti à l’ORTB' : 'Agent exonéré de l’ORTB', 'M11', 'Personnel', '${l['matricule']}', null, {'motif': motif});
    ToastsSigh.afficher(ctx, exonere ? '${l['agent']} est assujetti.' : '${l['agent']} est exonéré.', type: TypeToast.succes, annuler: annuler);
  }

  void _imprimer(BuildContext ctx, ContexteEcran c) {
    final p = _parametres(c);
    final radio = _red(p, 'radio'), tele = _red(p, 'tele');
    final rows = trierPar(_lignes(c).where((r) => r.categorie != 'aucune').toList(), (r) => r.agent);
    num somme(num Function(PaiLigneOrtbAgent) f) => rows.fold<num>(0, (a, r) => a + f(r));
    afficherApercu(
        ctx,
        pieceM9(c,
            titre: 'État des redevances ORTB',
            sousTitre: '${paiMois[_m]} ${paiAnnee(c)}',
            cartouche: [
              ('Période', '${paiMois[_m]} ${paiAnnee(c)}'),
              ('Agents redevables', nombre(rows.length)),
              ('ORTB Radio', '${nombre(rows.where((r) => r.radio > 0).length)} agents — ${_mf(radio.montant)} en ${radio.moisLabel}'),
              ('ORTB Télé', '${nombre(rows.where((r) => r.tele > 0).length)} agents — ${_mf(tele.montant)} en ${tele.moisLabel}'),
              ('Dû sur le mois', money(somme((r) => r.duCeMois))),
              ('Total de l’exercice', money(somme((r) => r.totalAnnuel))),
            ],
            tableaux: [
              TableauEtat(colonnes: [
                ColonneEtat(libelle: 'Matricule', valeur: (r) => r['matricule']),
                ColonneEtat(libelle: 'Agent', valeur: (r) => r['agent']),
                // On ne totalise PAS le salaire brut : ce n'est pas une redevance, et un total de bruts sur un état ORTB se lirait comme un montant dû.
                ColonneEtat(libelle: 'Salaire brut', droite: true, valeur: (r) => _mf(n(r['brut']))),
                ColonneEtat(libelle: 'ORTB Radio', droite: true, valeur: (r) => n(r['radio']) != 0 ? _mf(n(r['radio'])) : '—', somme: (r) => n(r['radio'])),
                ColonneEtat(libelle: 'ORTB Télé', droite: true, valeur: (r) => n(r['tele']) != 0 ? _mf(n(r['tele'])) : '—', somme: (r) => n(r['tele'])),
                ColonneEtat(libelle: 'Total annuel', droite: true, valeur: (r) => _mf(n(r['totalAnnuel'])), somme: (r) => n(r['totalAnnuel'])),
                ColonneEtat(libelle: 'Dû ce mois', droite: true, valeur: (r) => n(r['duCeMois']) != 0 ? _mf(n(r['duCeMois'])) : '—', somme: (r) => n(r['duCeMois'])),
              ], lignes: [
                for (final r in rows) _ligne(r)
              ], libelleTotal: 'TOTAL')
            ],
            signatures: [signComptable(c.magasin), signDaf(c.magasin)]));
  }

  @override
  Widget build(BuildContext context) {
    final c = ContexteEcran.of(context);
    return ListenableBuilder(
      listenable: ecoutePaie(c),
      builder: (context, _) {
        final p = _parametres(c);
        final radio = _red(p, 'radio'), tele = _red(p, 'tele');
        final rows = _lignes(c);
        final avecTele = rows.where((r) => r.tele > 0).toList();
        final duCeMois = rows.fold<num>(0, (a, r) => a + r.duCeMois);
        final totalExercice = rows.fold<num>(0, (a, r) => a + r.totalAnnuel);
        final lignes = [for (final r in rows) _ligne(r)];
        return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          CarteSigh(
              child: Wrap(spacing: 12, runSpacing: 12, crossAxisAlignment: WrapCrossAlignment.end, children: [
            commande(_mois!, largeur: 224),
            BoutonSigh(libelle: 'Imprimer l’état', icone: LucideIcons.printer, onPressed: () => _imprimer(context, c)),
            BoutonSigh(libelle: 'Obligations', icone: LucideIcons.bookOpenCheck, variante: VarianteBouton.secondaire, onPressed: () => c.aller('cfg-comptabilite')),
          ])),
          const SizedBox(height: 16),
          ...avisPaie(c),
          if (rows.isEmpty)
            const CorpsVideSigh('Redevances ORTB non calculables : aucun agent n’a de salaire de base renseigné.', icone: LucideIcons.radioTower)
          else ...[
          KpiGrilleSigh(kpis: [
            KpiSigh(
                libelle: 'ORTB Radio — tous les salariés',
                valeur: nombre(rows.length),
                icone: LucideIcons.radioTower,
                indice: '${money(rows.length * radio.montant)} en ${radio.moisLabel}'),
            KpiSigh(
                libelle: 'ORTB Télé — au-delà de ${_mf(p.seuilTele)}',
                valeur: nombre(avecTele.length),
                icone: LucideIcons.tv,
                ton: TonSigh.info,
                indice: '${money(avecTele.length * tele.montant)} en ${tele.moisLabel}'),
            KpiSigh(
                libelle: 'Cumul par agent au-delà du seuil',
                valeur: money(p.cumulMaximum),
                icone: LucideIcons.layers,
                ton: TonSigh.neutre,
                indice: '${_mf(radio.montant)} radio + ${_mf(tele.montant)} télé'),
            KpiSigh(
                libelle: 'Dû sur ${paiMois[_m]}',
                valeur: money(duCeMois),
                icone: LucideIcons.coins,
                ton: duCeMois != 0 ? TonSigh.attention : TonSigh.succes,
                indice: duCeMois != 0 ? 'Prélèvement du mois' : 'Aucun prélèvement ce mois'),
          ]),
          const SizedBox(height: 16),
          NoteSigh(
              'La radio et la télé sont deux redevances distinctes qui se cumulent : un salaire supérieur à ${_mf(p.seuilTele)} n’est pas dispensé de la radio, il acquitte les deux. '
              'Total dû sur l’exercice ${paiAnnee(c)} : ${money(totalExercice)} — ${money(rows.length * radio.montant)} en ${radio.moisLabel} (radio) et '
              '${money(avecTele.length * tele.montant)} en ${tele.moisLabel} (télé)'
              '${p.fiche['dateEffet'] != null ? ' ; paramètres en vigueur depuis le ${dateFR(DateTime.parse(isoJour(p.fiche['dateEffet'])))}' : ''}.',
              ton: TonSigh.info,
              icone: LucideIcons.landmark),
          const SizedBox(height: 16),
          TableauSigh(
            key: ValueKey('ortb:$_m'),
            titre: 'Redevances par agent — ${paiMois[_m]} ${paiAnnee(c)}',
            lignes: lignes,
            nomExport: 'redevance-ortb',
            taillePage: 20,
            triInitial: 'agent',
            filtres: [
              const FiltreTableau(nom: 'categorie', libelle: 'Catégories', options: [
                OptionChamp('les_deux', 'Radio + Télé'),
                OptionChamp('radio', 'Radio seule'),
                OptionChamp('aucune', 'Non redevable'),
                OptionChamp('exonere', 'Exonéré'),
              ]),
              FiltreTableau(
                  nom: 'etat',
                  libelle: 'État sur l’exercice',
                  options: const [OptionChamp('du', 'Dû ce mois'), OptionChamp('prelevee', 'Déjà prélevée'), OptionChamp('attente', 'À prélever')],
                  correspond: (r, v) => switch (v) {
                        'du' => n(r['duCeMois']) > 0,
                        'prelevee' => n(r['prelevee']) > 0,
                        _ => n(r['aPrelever']) > 0,
                      }),
            ],
            // ASSUJETTI OU EXONÉRÉ (Direction, 06/12/2026) : l'exonération se porte à la fiche de l'agent, avec son motif, journalisée ; le calcul n'en retient plus aucune ligne.
            actionsLigne: (ctx, l) => [
              if (c.droit.editer)
                BoutonIcone(
                    icone: l['categorie'] == 'exonere' ? LucideIcons.circleCheck : LucideIcons.circleSlash,
                    libelle: l['categorie'] == 'exonere' ? 'Rendre assujetti' : 'Exonérer',
                    onPressed: () => _basculerExoneration(context, c, l)),
            ],
            colonnes: [
              ColonneTableau(cle: 'matricule', libelle: 'Matricule', sansCoupure: true, rendu: (_, l) => monoTexte(l['matricule'])),
              ColonneTableau(cle: 'agent', libelle: 'Agent', texte: (l) => '${l['agent']}', rendu: (_, l) => cellAgent('${l['agent']}', '${l['poste']}')),
              ColonneTableau(cle: 'brut', libelle: 'Salaire brut', droite: true, texte: (l) => '${l['brut']}', rendu: (_, l) => cellMontant(n(l['brut']))),
              ColonneTableau(
                  cle: 'radio',
                  libelle: 'ORTB Radio',
                  droite: true,
                  texte: (l) => '${l['radio']}',
                  rendu: (_, l) => n(l['radio']) == 0 ? cellTexte('—', couleur: JetonsShell.slate400, taille: 12) : cellMontant(n(l['radio']))),
              ColonneTableau(
                  cle: 'tele',
                  libelle: 'ORTB Télé',
                  droite: true,
                  texte: (l) => '${l['tele']}',
                  rendu: (_, l) => n(l['tele']) == 0 ? cellSecondaire('non redevable') : cellMontant(n(l['tele']))),
              ColonneTableau(
                  cle: 'categorie',
                  libelle: 'Catégories',
                  texte: (l) => _r(l).categorieLabel,
                  rendu: (_, l) => l['categorie'] == 'aucune' || l['categorie'] == 'exonere'
                      ? cellSecondaire(_r(l).categorieLabel)
                      : BadgeSigh(_r(l).categorieLabel, ton: l['categorie'] == 'les_deux' ? TonSigh.navy : TonSigh.info)),
              ColonneTableau(cle: 'totalAnnuel', libelle: 'Total annuel', droite: true, texte: (l) => '${l['totalAnnuel']}', rendu: (_, l) => cellMontant(n(l['totalAnnuel']), fort: true)),
              ColonneTableau(
                  cle: 'duCeMois',
                  libelle: 'Dû ce mois',
                  droite: true,
                  texte: (l) => '${l['duCeMois']}',
                  rendu: (_, l) {
                    final r = _r(l);
                    if (r.duCeMois != 0) {
                      return Column(crossAxisAlignment: CrossAxisAlignment.end, mainAxisSize: MainAxisSize.min, children: [
                        cellTexte(_mf(r.duCeMois), couleur: JetonsShell.warning700, poids: FontWeight.w600),
                        cellSecondaire(r.libelleDuCeMois),
                      ]);
                    }
                    if (r.aPrelever != 0) return cellSecondaire('à prélever · ${r.resume}');
                    if (r.prelevee != 0) return const BadgeSigh('Déjà prélevée', ton: TonSigh.succes);
                    return cellTexte('—');
                  }),
            ],
          ),
          ],
        ]);
      },
    );
  }
}
