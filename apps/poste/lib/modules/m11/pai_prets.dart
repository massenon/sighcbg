import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sigh_domaine/sigh_domaine.dart';

import '../../donnees/magasin.dart';
import '../../kit/kit.dart';
import '../../shell/contexte_ecran.dart';
import '../m13/adm_commun.dart';
import '../m3/surv_commun.dart' show sectionDetail;
import '../../impression/apercu.dart';
import '../../impression/piece.dart';
import 'pai_commun.dart';

/// `m11-prets-etudes` — « Prêts et avances » : les décaissements consentis au personnel, recouvrés par retenue sur salaire. Dispositif relevé sur la
/// description de poste de l'Assistant de Direction (« suivre les décaissements et les recouvrements des prêts-études »).
///
/// LA RÈGLE QUI COMPTE : une échéance est retenue au bulletin du SEUL MOIS de son échéance — la porter chaque mois la prélèverait autant de fois qu'il y a
/// de bulletins (le piège des redevances ORTB et des participations aux événements). Un prêt ne se supprime pas : il s'ARCHIVE (RG-14) avec son motif ; ces
/// sommes TRANSITENT — ni charge ni recette, une créance sur l'agent. L'échéancier est CALCULÉ, jamais saisi : le total vaut le montant accordé au franc
/// près, le reliquat d'arrondi tombe sur la dernière échéance.
///
/// E689 levé : le calcul de la paie retient l'échéance du mois (`paiCalculer`, `pretsDetail`) et la validation du lot l'écrit dans `retenues`.
///
/// PRÊTS V2 (Direction, 06/12/2026) : un prêt saisi est « à valider » par la Direction (jamais par son auteur) et ne retient rien avant ; il se SUSPEND (motif) et se
/// REPREND (les échéances de la suspension glissent), une échéance se REPORTE au mois suivant ; la RECONNAISSANCE DE DETTE s'imprime en PDF.
class EcranPretsEtudes extends StatelessWidget with EcranMaquette {
  const EcranPretsEtudes({super.key});

  @override
  String get titre => 'Prêts et avances';

  @override
  String get description => 'Décaissements consentis au personnel et recouvrement par retenue sur salaire.';

  @override
  String get regle =>
      'Une échéance est retenue au bulletin du seul mois de son échéance. La porter chaque mois la prélèverait autant de fois qu’il y a de bulletins — c’est le piège déjà rencontré sur les redevances ORTB et les participations aux événements. Un prêt s’archive, il ne se supprime pas : les échéances déjà retenues l’ont été sur des bulletins émis.';

  static List<ChampDef> _champs(Magasin mag) => [
        ChampDef(
            nom: 'employeId',
            libelle: 'Agent bénéficiaire',
            type: TypeChamp.select,
            requis: true,
            options: [for (final a in mag.collection('personnel').actives) OptionChamp('${a['id']}', '${a['nomComplet']}')]),
        ChampDef(nom: 'nature', libelle: 'Nature', type: TypeChamp.select, requis: true, options: [
          for (final (c, l) in enumNaturesPret.paires) OptionChamp(c, l),
        ]),
        const ChampDef(nom: 'objet', libelle: 'Objet', requis: true),
        const ChampDef(nom: 'montant', libelle: 'Montant accordé (FCFA)', type: TypeChamp.nombre, requis: true),
        const ChampDef(nom: 'dateAccord', libelle: 'Date d’accord', type: TypeChamp.date, requis: true),
        ChampDef(
            nom: 'premiereEcheance',
            libelle: 'Premier mois de retenue',
            requis: true,
            indicatif: 'AAAA-MM',
            valider: (v, _) => RegExp(r'^\d{4}-(0[1-9]|1[0-2])$').hasMatch('$v'.trim()) ? null : 'Mois attendu au format AAAA-MM.'),
        const ChampDef(
            nom: 'nbEcheances',
            libelle: 'Nombre d’échéances mensuelles',
            type: TypeChamp.nombre,
            requis: true,
            aide: 'Le montant est réparti à parts égales ; le dernier arrondi porte le reliquat.'),
        const ChampDef(nom: 'autorisePar', libelle: 'Autorisé par', requis: true),
      ];

  /// Les nombres du formulaire sont des NOMBRES dans la fiche (`type: 'money'` / `'number'` de la maquette).
  static Fiche _chiffres(Map<String, Object?> v) => {
        ...v,
        'montant': admNombre(v['montant']),
        'nbEcheances': admNombre(v['nbEcheances']),
        'premiereEcheance': '${v['premiereEcheance']}'.trim(),
      };

  static String _moisLisible(String mois) {
    final d = DateTime(int.parse(mois.substring(0, 4)), int.parse(mois.substring(5, 7)), 1);
    return moisAnnee(d);
  }

  Widget _detail(Fiche r) {
    final e = paiEcheancier(r);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      DescListeSigh([
        ('Référence', '${r['reference']}'),
        ('Agent', '${r['agent']}'),
        ('Matricule', r['matricule'] == null ? '—' : '${r['matricule']}'),
        ('Nature', paiNaturePret(r['nature'])),
        ('Objet', '${r['objet']}'),
        ('Montant accordé', money(r['montant'])),
        ('Date d’accord', dateFR(DateTime.parse('${r['dateAccord']}'))),
        ('Autorisé par', '${r['autorisePar']}'),
        ('Reste à recouvrer', money(paiSoldePret(r))),
        ('Statut', _statut(r).$1),
        if (r['suspendu'] == true) ('Suspendu depuis', '${r['suspenduDepuis'] ?? '—'} — ${r['motifSuspension'] ?? ''}'),
        if ((r['reports'] as List? ?? const []).isNotEmpty) ('Mois reportés', [for (final x in r['reports'] as List) _moisLisible('$x')].join(', ')),
      ]),
      sectionDetail(
          'Échéancier',
          MiniTableauSigh(colonnes: [
            ColonneMini('Rang', (x) => '${x['rang']}'),
            ColonneMini('Mois de retenue', (x) => '${x['mois']}'),
            ColonneMini('Montant', (x) => '${x['montant']}'),
            ColonneMini('État', (x) => '${x['etat']}'),
          ], lignes: [
            for (final x in e) {'rang': '${x.rang}', 'mois': _moisLisible(x.mois), 'montant': money(x.montant), 'etat': x.retenue ? 'Retenue effectuée' : 'À retenir'}
          ])),
      const SizedBox(height: 16),
      const NoteSigh('Chaque échéance figure au bulletin du seul mois indiqué. La porter tous les mois la prélèverait autant de fois qu’il y a de bulletins.',
          ton: TonSigh.info, icone: LucideIcons.calendarCheck),
    ]);
  }

  static String _mensualite(Fiche r) {
    final e = paiEcheancier(r);
    return e.isEmpty ? '—' : money(e.first.montant);
  }

  static (String, TonSigh) _statut(Fiche r) {
    final s = paiStatutPret(r);
    final ton = switch (s) { 'a_valider' => TonSigh.attention, 'refuse' => TonSigh.danger, 'suspendu' => TonSigh.neutre, 'solde' => TonSigh.succes, _ => TonSigh.info };
    return (paiLibellesStatutPret[s] ?? s, ton);
  }

  /// Une petite saisie (mois, motif) dans une modale ; [enregistrer] rend un refus nommé ou `null`.
  void _saisie(BuildContext ctx, String titre, List<ChampDef> champs, String libelleOk, String? Function(Map<String, Object?> v) enregistrer) {
    final ctl = ControleurFormulaire(champs, const {});
    afficherModale<void>(ctx,
        titre: titre,
        corps: FormulaireSigh(controleur: ctl),
        pied: (fermer) => [
              BoutonSigh(libelle: 'Annuler', variante: VarianteBouton.secondaire, onPressed: fermer),
              BoutonSigh(
                  libelle: libelleOk,
                  onPressed: () {
                    final v = ctl.valider();
                    if (v == null) return;
                    final refus = enregistrer(v);
                    if (refus != null) {
                      ToastsSigh.afficher(ctx, 'Opération refusée.', type: TypeToast.erreur, detail: refus);
                      return;
                    }
                    fermer();
                  }),
            ]);
  }

  List<OptionChamp> _moisARetenir(Fiche r) => [for (final e in paiEcheancier(r)) if (!e.retenue) OptionChamp(e.mois, _moisLisible(e.mois))];

  void _valider(BuildContext ctx, ContexteEcran c, Fiche r, {required bool accorder}) {
    final a = auteurPaie(c);
    final refus = paiRefusValidationPret(r, validateur: a.nom, validateurId: a.id);
    if (refus != null) {
      ToastsSigh.afficher(ctx, 'Décision refusée.', type: TypeToast.erreur, detail: '${refus.texte} ${refus.geste}');
      return;
    }
    final annuler = c.magasin.collection('pretsEtudes').mettreAJour(r['id'], {'statutPret': accorder ? 'valide' : 'refuse', 'decidePar': a.nom, 'decideParId': a.id, 'dateDecision': iso(c.aujourdhui)});
    c.magasin.journaliser(accorder ? 'Prêt validé' : 'Prêt refusé', 'M11', 'Pret', '${r['reference']}', null, {'par': a.nom});
    ToastsSigh.afficher(ctx, accorder ? 'Prêt ${r['reference']} validé.' : 'Prêt ${r['reference']} refusé.', type: TypeToast.succes, annuler: annuler);
  }

  void _suspendre(BuildContext ctx, ContexteEcran c, Fiche r) => _saisie(ctx, 'Suspendre le prêt ${r['reference']}', [
        ChampDef(nom: 'mois', libelle: 'À partir du mois', type: TypeChamp.select, requis: true, options: _moisARetenir(r)),
        const ChampDef(nom: 'motif', libelle: 'Motif', requis: true),
      ], 'Suspendre', (v) {
        final x = paiSuspendrePret(r, '${v['mois']}', '${v['motif']}');
        if (x.refus != null) return '${x.refus!.texte} ${x.refus!.geste}';
        c.magasin.collection('pretsEtudes').mettreAJour(r['id'], x.champs!);
        c.magasin.journaliser('Prêt suspendu', 'M11', 'Pret', '${r['reference']}', null, x.champs);
        ToastsSigh.afficher(ctx, 'Prêt ${r['reference']} suspendu.', type: TypeToast.succes, detail: 'Aucune échéance n’est retenue tant qu’il est suspendu.');
        return null;
      });

  void _reprendre(BuildContext ctx, ContexteEcran c, Fiche r) => _saisie(ctx, 'Reprendre le prêt ${r['reference']}', [
        ChampDef(
            nom: 'mois',
            libelle: 'Premier mois de retenue à la reprise',
            requis: true,
            indicatif: 'AAAA-MM',
            valider: (v, _) => RegExp(r'^\d{4}-(0[1-9]|1[0-2])$').hasMatch('$v'.trim()) ? null : 'Mois attendu au format AAAA-MM.'),
      ], 'Reprendre', (v) {
        final x = paiReprendrePret(r, '${v['mois']}'.trim());
        if (x.refus != null) return '${x.refus!.texte} ${x.refus!.geste}';
        c.magasin.collection('pretsEtudes').mettreAJour(r['id'], x.champs!);
        c.magasin.journaliser('Prêt repris', 'M11', 'Pret', '${r['reference']}', null, x.champs);
        ToastsSigh.afficher(ctx, 'Prêt ${r['reference']} repris.', type: TypeToast.succes, detail: 'Les échéances de la suspension sont reportées.');
        return null;
      });

  void _reporter(BuildContext ctx, ContexteEcran c, Fiche r) => _saisie(ctx, 'Reporter une échéance du prêt ${r['reference']}', [
        ChampDef(nom: 'mois', libelle: 'Échéance à reporter', type: TypeChamp.select, requis: true, options: _moisARetenir(r)),
      ], 'Reporter', (v) {
        final x = paiReporterEcheance(r, '${v['mois']}');
        if (x.refus != null) return '${x.refus!.texte} ${x.refus!.geste}';
        final annuler = c.magasin.collection('pretsEtudes').mettreAJour(r['id'], {'reports': x.reports});
        c.magasin.journaliser('Échéance de prêt reportée', 'M11', 'Pret', '${r['reference']}', null, {'mois': v['mois']});
        ToastsSigh.afficher(ctx, 'Échéance reportée au mois suivant.', type: TypeToast.succes, annuler: annuler);
        return null;
      });

  /// LA RECONNAISSANCE DE DETTE : l'agent reconnaît devoir le montant accordé, remboursable selon l'échéancier calculé ; signée de l'agent et de la Direction.
  void _reconnaissance(BuildContext ctx, ContexteEcran c, Fiche r) {
    final e = paiEcheancier(r);
    afficherApercu(
        ctx,
        pieceM9(c,
            titre: 'Reconnaissance de dette',
            sousTitre: '${r['reference']}',
            cartouche: [
              ('Agent', '${r['agent']}'),
              ('Matricule', '${r['matricule'] ?? '—'}'),
              ('Nature', paiNaturePret(r['nature'])),
              ('Montant accordé', money(r['montant'])),
              ('Date d’accord', dateFR(DateTime.parse('${r['dateAccord']}'))),
              ('Échéances', '${e.length}'),
            ],
            blocs: [
              BlocTexte('Je soussigné(e) ${r['agent']}, matricule ${r['matricule'] ?? '—'}, reconnais devoir à l’employeur la somme de ${money(r['montant'])} au titre de : ${r['objet']}. '
                  'Je m’engage à la rembourser par retenue sur mon salaire, selon l’échéancier ci-dessous, chaque échéance au bulletin du seul mois indiqué.'),
              BlocTableau(TableauEtat(colonnes: [
                ColonneEtat(libelle: 'Rang', valeur: (x) => x['rang']),
                ColonneEtat(libelle: 'Mois de retenue', valeur: (x) => x['mois']),
                ColonneEtat(libelle: 'Montant', droite: true, valeur: (x) => x['montant']),
              ], lignes: [
                for (final x in e) {'rang': '${x.rang}', 'mois': _moisLisible(x.mois), 'montant': money(x.montant, avecDevise: false)}
              ])),
              const BlocTexte('En cas de départ de la clinique, le solde restant dû devient exigible et se retient sur le dernier règlement.', italique: true),
            ],
            signatures: [Signature('L’Agent', nom: '${r['agent']}', mention: 'Lu et approuvé, bon pour reconnaissance de dette'), signDirection(c.magasin, 'Accord')]));
  }

  List<Widget> _actions(BuildContext ctx, ContexteEcran c, CollectionMagasin col, Fiche r) {
    final s = paiStatutPret(r);
    return [
      BoutonIcone(icone: LucideIcons.eye, libelle: 'Consulter', onPressed: () => _consulter(ctx, r)),
      BoutonIcone(icone: LucideIcons.fileSignature, libelle: 'Reconnaissance de dette', onPressed: () => _reconnaissance(ctx, c, r)),
      if (c.droit.editer && s == 'a_valider') ...[
        BoutonIcone(icone: LucideIcons.badgeCheck, libelle: 'Valider (Direction)', onPressed: () => _valider(ctx, c, r, accorder: true)),
        BoutonIcone(icone: LucideIcons.ban, libelle: 'Refuser (Direction)', onPressed: () => _valider(ctx, c, r, accorder: false)),
      ],
      // Un prêt à valider ou en cours se MODIFIE (l'échéancier se recalcule ; les mois déjà retenus le restent) ; suspendu, refusé ou soldé : non.
      if (c.droit.editer && (s == 'a_valider' || s == 'valide')) ...[
        BoutonIcone(
            icone: LucideIcons.pencil,
            libelle: 'Modifier',
            onPressed: () => admSaisir(ctx,
                col: col, existante: r, champs: _champs(c.magasin), titreCreation: 'Prêt-études ou avance sur salaire', entite: 'Prêt', fiche: (v, e) => _chiffres(v))),
      ],
      if (c.droit.editer && s == 'valide') ...[
        BoutonIcone(icone: LucideIcons.calendarClock, libelle: 'Reporter une échéance', onPressed: () => _reporter(ctx, c, r)),
        BoutonIcone(icone: LucideIcons.pause, libelle: 'Suspendre', onPressed: () => _suspendre(ctx, c, r)),
      ],
      if (c.droit.editer && s == 'suspendu') BoutonIcone(icone: LucideIcons.play, libelle: 'Reprendre', onPressed: () => _reprendre(ctx, c, r)),
      if (c.droit.annuler) BoutonIcone(icone: LucideIcons.archive, libelle: 'Archiver', onPressed: () => admArchiver(ctx, col, r)),
    ];
  }

  void _consulter(BuildContext ctx, Fiche r) => afficherTiroir<void>(ctx, titre: '${r['reference']} — ${r['agent']}', sousTitre: '', largeurMax: 672, corps: _detail(r));

  @override
  Widget build(BuildContext context) {
    final c = ContexteEcran.of(context);
    final col = c.magasin.collection('pretsEtudes');
    return ListenableBuilder(
      listenable: col,
      builder: (context, _) {
        final rows = col.actives;
        final enCours = rows.where((r) => paiSoldePret(r) > 0);
        final encours = rows.fold<num>(0, (a, r) => a + paiSoldePret(r));
        final accorde = rows.fold<num>(0, (a, r) => a + n(r['montant']));
        // `C.sortBy(rows, 'dateAccord').reverse()` : le plus récent d'abord.
        final lignes = trierPar(rows, (r) => r['dateAccord']).reversed.toList();
        return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          KpiGrilleSigh(kpis: [
            KpiSigh(libelle: 'Prêts et avances', valeur: nombre(rows.length), icone: LucideIcons.graduationCap),
            KpiSigh(
                libelle: 'En cours de remboursement',
                valeur: nombre(enCours.length),
                icone: LucideIcons.clock,
                ton: enCours.isNotEmpty ? TonSigh.attention : TonSigh.succes),
            KpiSigh(libelle: 'Total accordé', valeur: money(accorde), icone: LucideIcons.handCoins, ton: TonSigh.info),
            KpiSigh(libelle: 'Reste à recouvrer', valeur: money(encours), icone: LucideIcons.wallet, ton: encours != 0 ? TonSigh.attention : TonSigh.succes),
          ]),
          const SizedBox(height: 16),
          const NoteSigh(
              'Ces sommes transitent : un prêt n’est ni une charge ni une recette, c’est une créance sur l’agent. Elle se solde par des retenues, chacune portée au bulletin du seul mois de son échéance.',
              ton: TonSigh.info,
              icone: LucideIcons.arrowLeftRight),
          const SizedBox(height: 16),
          TableauSigh(
            lignes: lignes,
            nomExport: 'export',
            messageVide: 'Aucun prêt ni avance enregistré.',
            actions: [
              if (c.droit.editer)
                BoutonSigh(
                    libelle: 'Nouveau prêt ou avance',
                    icone: LucideIcons.plus,
                    taille: TailleBouton.sm,
                    onPressed: () => admSaisir(context,
                        col: col,
                        champs: _champs(c.magasin),
                        titreCreation: 'Prêt-études ou avance sur salaire',
                        entite: 'Prêt',
                        prefixeId: 'PRT',
                        fiche: (v, _) {
                          final a = c.magasin.collection('personnel').actives.where((x) => x['id'] == v['employeId']).firstOrNull;
                          final auteur = auteurPaie(c);
                          // Un prêt saisi attend la validation de la Direction : il ne retient rien avant (`paiPretRetenable`).
                          return {
                            ...paiPretTransform(_chiffres(v), a, reference: numeroSuivant('paie.prets', date: c.aujourdhui, existants: col.toutes)),
                            'statutPret': 'a_valider',
                            'creePar': auteur.nom,
                            if (auteur.id != null) 'creeParId': auteur.id,
                          };
                        })),
            ],
            colonnes: [
              const ColonneTableau(cle: 'reference', libelle: 'Référence'),
              const ColonneTableau(cle: 'agent', libelle: 'Agent'),
              ColonneTableau(cle: 'nature', libelle: 'Nature', texte: (r) => paiNaturePret(r['nature']), rendu: (_, r) => cellTexte(paiNaturePret(r['nature']))),
              const ColonneTableau(cle: 'objet', libelle: 'Objet'),
              ColonneTableau(cle: 'montant', libelle: 'Accordé', droite: true, texte: (r) => money(r['montant']), rendu: (_, r) => cellTexte(money(r['montant']))),
              ColonneTableau(
                  cle: 'solde',
                  libelle: 'Reste dû',
                  droite: true,
                  valeur: paiSoldePret,
                  texte: (r) => paiSoldePret(r) != 0 ? money(paiSoldePret(r)) : 'soldé',
                  rendu: (_, r) => paiSoldePret(r) != 0 ? cellTexte(money(paiSoldePret(r)), couleur: const Color(0xFFB45309), poids: FontWeight.w600) : const BadgeSigh('soldé', ton: TonSigh.succes)),
              ColonneTableau(cle: 'mensualite', libelle: 'Mensualité', droite: true, texte: (r) => _mensualite(r), rendu: (_, r) => cellTexte(_mensualite(r))),
              ColonneTableau(
                  cle: 'rembourse',
                  libelle: 'Remboursé',
                  droite: true,
                  valeur: (r) => n(r['montant']) - paiSoldePret(r),
                  texte: (r) => money(n(r['montant']) - paiSoldePret(r)),
                  rendu: (_, r) => cellTexte(money(n(r['montant']) - paiSoldePret(r)))),
              ColonneTableau(
                  cle: 'statutPret',
                  libelle: 'Statut',
                  valeur: (r) => paiStatutPret(r),
                  texte: (r) => _statut(r).$1,
                  rendu: (_, r) => BadgeSigh(_statut(r).$1, ton: _statut(r).$2)),
              ColonneTableau(
                  cle: 'avancement',
                  libelle: 'Échéances',
                  valeur: (r) => paiEcheancier(r).where((x) => x.retenue).length,
                  texte: (r) => '${paiEcheancier(r).where((x) => x.retenue).length} / ${paiEcheancier(r).length}',
                  rendu: (_, r) => Center(child: cellTexte('${paiEcheancier(r).where((x) => x.retenue).length} / ${paiEcheancier(r).length}'))),
            ],
            archivage: ArchivageLot(collection: col, droit: c.droit.annuler),
            actionsLigne: (ctx, r) => _actions(context, c, col, r),
          ),
        ]);
      },
    );
  }
}
