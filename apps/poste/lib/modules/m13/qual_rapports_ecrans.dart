import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sigh_domaine/sigh_domaine.dart';

import '../../core/jetons_shell.dart';
import '../../donnees/satisfaction_poste.dart';
import '../../impression/apercu.dart';
import '../../impression/piece.dart';
import '../../kit/kit.dart';
import '../../shell/contexte_ecran.dart';
import '../../shell/gestes_ecran.dart';

/// LES RAPPORTS DE SATISFACTION POUR LA DIRECTION, LA MODÉRATION DES COMMENTAIRES ET L'APPRÉCIATION DU PERSONNEL (23/11/2026, décision AV) : trois onglets de l'écran
/// `adm-satisfaction`. Aucune règle ici : tout vient de `qual_rapports.dart`, d'après les réglages lus en base.
SatisfactionPoste satisfactionPoste(ContexteEcran c) =>
    SatisfactionPoste(c.magasin, auteur: () => c.agent.nom, role: c.role, horloge: () => c.aujourdhui, gestesEnForce: () => droitsGestesEcran(c));

TextStyle _corps([Color couleur = JetonsShell.slate700]) => TextStyle(color: couleur, fontSize: 14, height: 20 / 14);

// ------------------------------------------------------------------------------------------------------------------------------------------
// La pièce imprimable : aucun commentaire autre que PUBLIÉ n'y entre.
// ------------------------------------------------------------------------------------------------------------------------------------------

/// La pièce A4 du rapport de la Direction. Les commentaires imprimés sont ceux du rapport, c'est-à-dire les seuls PUBLIÉS (coordonnées masquées) ; les commentaires à modérer et
/// masqués n'y figurent qu'en NOMBRE.
PieceA4 pieceRapportSatisfaction(QualRapportDirection r, {required DateTime edite, required String utilisateur, QualAppreciationPersonnel? personnel}) {
  String f(String s) => DateTime.tryParse(s) == null ? 'sans borne' : dateFR(DateTime.parse(s));
  List<ColonneEtat> colonnes(String premiere) => [
        ColonneEtat(libelle: premiere, valeur: (x) => '${x['l']}'),
        ColonneEtat(libelle: 'Réponses', droite: true, valeur: (x) => nombre(x['n'])),
        ColonneEtat(libelle: 'Note moyenne', droite: true, valeur: (x) => '${x['moy']}'),
        ColonneEtat(libelle: 'Satisfaction (4 ou 5)', droite: true, valeur: (x) => '${x['sat']}'),
        ColonneEtat(libelle: 'Recommandation', droite: true, valeur: (x) => '${x['reco']}'),
      ];
  Map<String, Object?> ligne(QualLigneRapport l) => {'l': l.libelle, 'n': l.reponses, 'moy': l.noteMoyenne == null ? '—' : '${l.noteMoyenne}', 'sat': l.tauxSatisfaction, 'reco': l.recommandation};
  return PieceA4(
      titre: 'Rapport de satisfaction des patients',
      sousTitre: 'Du ${f(r.du)} au ${f(r.au)}',
      reference: PieceA4.reference_(edite, ImpressionPoste.prochainNumero()),
      utilisateur: utilisateur,
      edite: edite,
      cartouche: [
        ('Questionnaire', r.titre),
        ('Réponses', nombre(r.global.reponses)),
        ('Taux de satisfaction', r.global.tauxSatisfaction),
        ('Recommandation', r.global.recommandation),
        ('Taux de réponse', r.tauxReponse),
      ],
      filtres: [('Du', r.du), ('Au', r.au), ('Tendance', r.granularite == 'semaine' ? 'par semaine' : 'par mois')],
      blocs: [
        BlocTableau(TableauEtat(colonnes: colonnes('Point de collecte'), lignes: [for (final l in r.parPoint) ligne(l)]), titre: 'Par point de collecte'),
        BlocTableau(TableauEtat(colonnes: colonnes('Service'), lignes: [for (final l in r.parService) ligne(l)]), titre: 'Par service'),
        BlocTableau(TableauEtat(colonnes: colonnes(r.granularite == 'semaine' ? 'Semaine' : 'Mois'), lignes: [for (final l in r.tendance) ligne(l)]), titre: 'Tendance dans le temps'),
        BlocTableau(
            TableauEtat(colonnes: [
              ColonneEtat(libelle: 'Thème récurrent', valeur: (x) => '${x['t']}'),
              ColonneEtat(libelle: 'Commentaires', droite: true, valeur: (x) => nombre(x['n'])),
            ], lignes: [
              for (final t in r.themes) {'t': t.libelle, 'n': t.nombre}
            ]),
            titre: 'Thèmes des commentaires publiés'),
        if (r.commentaires.isNotEmpty) const BlocTexte('Commentaires publiés (modérés par la Direction)', gras: true),
        for (final x in r.commentaires.take(30)) BlocTexte('« ${x.texte} »${x.point == null ? '' : ' — ${x.point}'}', italique: true),
        BlocTexte('${nombre(r.aModerer)} commentaire(s) en attente de modération et ${nombre(r.masques)} masqué(s) ne sont pas reproduits. ${QualSatisfaction.noteTauxReponse}', italique: true),
        if (personnel != null) ...[
          BlocTableau(
              TableauEtat(colonnes: [
                ColonneEtat(libelle: 'Catégorie du personnel', valeur: (x) => '${x['c']}'),
                ColonneEtat(libelle: 'Réponses', droite: true, valeur: (x) => '${x['n']}'),
                ColonneEtat(libelle: 'Note moyenne', droite: true, valeur: (x) => '${x['m']}'),
                ColonneEtat(libelle: 'Satisfaction (4 ou 5)', droite: true, valeur: (x) => '${x['s']}'),
              ], lignes: [
                for (final l in personnel.lignes) {'c': l.libelle, 'n': nombre(l.reponses), 'm': l.noteMoyenne == null ? '—' : '${l.noteMoyenne}', 's': l.tauxSatisfaction}
              ]),
              titre: 'Appréciation du personnel, par catégorie'),
          BlocTexte(personnel.regle, italique: true),
        ],
      ],
      signatures: const [Signature('La Direction')]);
}

// ------------------------------------------------------------------------------------------------------------------------------------------
// Onglet « Rapport de la Direction »
// ------------------------------------------------------------------------------------------------------------------------------------------

class OngletRapportDirection extends StatefulWidget {
  const OngletRapportDirection({super.key});
  @override
  State<OngletRapportDirection> createState() => _EtatRapport();
}

class _Filtre {
  _Filtre(this.def, Object? initial) : controleur = ControleurFormulaire([def], {def.nom: initial ?? ''});
  final ChampDef def;
  final ControleurFormulaire controleur;
  String get valeur => '${controleur[def.nom] ?? ''}';
}

class _EtatRapport extends State<OngletRapportDirection> {
  List<_Filtre> _f = const [];

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_f.isNotEmpty) return;
    final c = ContexteEcran.of(context);
    _f = [
      _Filtre(const ChampDef(nom: 'rp_du', libelle: 'Du', type: TypeChamp.date), iso(DateTime(c.aujourdhui.year, c.aujourdhui.month - 5, 1))),
      _Filtre(const ChampDef(nom: 'rp_au', libelle: 'Au', type: TypeChamp.date), iso(c.aujourdhui)),
      _Filtre(const ChampDef(nom: 'rp_gran', libelle: 'Tendance', type: TypeChamp.select, options: [OptionChamp('mois', 'Par mois'), OptionChamp('semaine', 'Par semaine')]), 'mois'),
    ];
    for (final x in _f) {
      x.controleur.addListener(_maj);
    }
  }

  @override
  void dispose() {
    for (final x in _f) {
      x.controleur.removeListener(_maj);
      x.controleur.dispose();
    }
    super.dispose();
  }

  void _maj() {
    if (mounted) setState(() {});
  }

  String _v(String k) => _f.firstWhere((x) => x.def.nom == k).valeur;

  @override
  Widget build(BuildContext context) {
    final c = ContexteEcran.of(context);
    final p = satisfactionPoste(c);
    final r = p.rapport(du: _v('rp_du'), au: _v('rp_au'), granularite: _v('rp_gran'));
    if (r == null) return const CorpsVideSigh('Aucune enquête de satisfaction — en créer une à l’écran des enquêtes.', icone: LucideIcons.clipboardList);
    final pers = p.appreciation(du: _v('rp_du'), au: _v('rp_au'));
    Widget tableauLignes(String titre, String premiere, List<QualLigneRapport> l, String nomExport) => TableauSigh(
        titre: titre,
        taillePage: 10,
        nomExport: nomExport,
        lignes: [
          for (final x in l) {'l': x.libelle, 'n': x.reponses, 'moy': x.noteMoyenne == null ? '—' : '${x.noteMoyenne}', 'sat': x.tauxSatisfaction, 'reco': x.recommandation}
        ],
        colonnes: [
          ColonneTableau(cle: 'l', libelle: premiere, rendu: (_, x) => Text('${x['l']}', style: _corps(JetonsShell.slate800))),
          const ColonneTableau(cle: 'n', libelle: 'Réponses', droite: true),
          const ColonneTableau(cle: 'moy', libelle: 'Note moyenne', droite: true),
          const ColonneTableau(cle: 'sat', libelle: 'Satisfaction (4 ou 5)', droite: true),
          const ColonneTableau(cle: 'reco', libelle: 'Recommandation', droite: true),
        ]);
    final calculables = [for (final t in r.tendance) if (t.notesValides > 0) t];
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      CarteSigh(
          child: Wrap(spacing: 12, runSpacing: 12, crossAxisAlignment: WrapCrossAlignment.end, children: [
        for (final x in _f) SizedBox(width: 220, child: FormulaireSigh(key: Key('qual:rapport:${x.def.nom}'), controleur: x.controleur)),
        BoutonSigh(
            libelle: 'Imprimer le rapport',
            icone: LucideIcons.printer,
            onPressed: () => afficherApercu(context, pieceRapportSatisfaction(r, edite: c.aujourdhui, utilisateur: c.agent.nom, personnel: pers))),
      ])),
      const SizedBox(height: 16),
      KpiGrilleSigh(kpis: [
        KpiSigh(libelle: 'Réponses', valeur: nombre(r.global.reponses), icone: LucideIcons.messagesSquare, ton: TonSigh.navy),
        KpiSigh(libelle: 'Taux de satisfaction (notes 4 ou 5)', valeur: r.global.tauxSatisfaction, icone: LucideIcons.smile, ton: TonSigh.succes, indice: 'sur les notes valides'),
        KpiSigh(libelle: 'Recommandation', valeur: r.global.recommandation, icone: LucideIcons.thumbsUp, ton: TonSigh.info),
        KpiSigh(libelle: 'Taux de réponse', valeur: r.tauxReponse, icone: LucideIcons.circleHelp, ton: TonSigh.neutre, indice: 'passages à l’accueil non comptés'),
      ]),
      const SizedBox(height: 16),
      tableauLignes('Par point de collecte', 'Point de collecte', r.parPoint, 'satisfaction-par-point'),
      const SizedBox(height: 16),
      tableauLignes('Par service', 'Service', r.parService, 'satisfaction-par-service'),
      const SizedBox(height: 16),
      CarteSigh(
          titre: 'Tendance : taux de satisfaction ${r.granularite == 'semaine' ? 'par semaine' : 'par mois'}',
          child: calculables.isEmpty
              ? const VideSigh('Aucune note valide sur la période : le taux n’est pas calculable.', icone: LucideIcons.chartColumn)
              : GraphiqueBarres(
                  hauteur: 220,
                  etiquettes: [for (final t in calculables) t.libelle],
                  series: [SerieGraphique('Satisfaction (%)', [for (final t in calculables) t.notesSatisfaites / t.notesValides * 100])])),
      const SizedBox(height: 16),
      tableauLignes('Détail de la tendance', r.granularite == 'semaine' ? 'Semaine' : 'Mois', r.tendance, 'satisfaction-tendance'),
      const SizedBox(height: 16),
      CarteSigh(
          titre: 'Thèmes récurrents des commentaires publiés',
          child: r.themes.isEmpty
              ? const VideSigh('Aucun thème : aucun commentaire publié ne correspond aux mots-clés du référentiel.', icone: LucideIcons.tags)
              : GraphiqueBarres(horizontal: true, hauteur: 40.0 * r.themes.length + 60, etiquettes: [for (final t in r.themes) t.libelle], series: [
                  SerieGraphique('Commentaires', [for (final t in r.themes) t.nombre])
                ])),
      const SizedBox(height: 8),
      NoteSigh(
          '${nombre(r.aModerer)} commentaire(s) en attente de modération et ${nombre(r.masques)} masqué(s) : ils ne comptent dans aucun thème et ne s’impriment pas. Les mots-clés des thèmes se règlent en base (valeurs d’attente, à valider par la Direction).',
          icone: LucideIcons.shieldCheck),
      if (pers != null) ...[const SizedBox(height: 16), _CartePersonnel(pers)],
    ]);
  }
}

class _CartePersonnel extends StatelessWidget {
  const _CartePersonnel(this.a);
  final QualAppreciationPersonnel a;
  @override
  Widget build(BuildContext context) => CarteSigh(
      titre: 'Appréciation du personnel, par catégorie',
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (a.lignes.isEmpty)
          VideSigh('Aucune catégorie n’atteint ${a.effectifMinimal} réponses : rien n’est détaillé.', icone: LucideIcons.users)
        else
          TableauSigh(taillePage: 10, nomExport: 'appreciation-personnel', lignes: [
            for (final l in a.lignes) {'c': l.libelle, 'n': l.reponses, 'm': l.noteMoyenne == null ? '—' : '${l.noteMoyenne}', 's': l.tauxSatisfaction}
          ], colonnes: const [
            ColonneTableau(cle: 'c', libelle: 'Catégorie'),
            ColonneTableau(cle: 'n', libelle: 'Réponses', droite: true),
            ColonneTableau(cle: 'm', libelle: 'Note moyenne', droite: true),
            ColonneTableau(cle: 's', libelle: 'Satisfaction (4 ou 5)', droite: true),
          ]),
        const SizedBox(height: 8),
        NoteSigh('${a.regle}${a.total == null ? ' Le total n’est pas donné : il permettrait de retrouver l’effectif d’une catégorie masquée.' : ''}', icone: LucideIcons.shieldCheck),
      ]));
}

// ------------------------------------------------------------------------------------------------------------------------------------------
// Onglet « Modération »
// ------------------------------------------------------------------------------------------------------------------------------------------

class OngletModeration extends StatefulWidget {
  const OngletModeration({super.key});
  @override
  State<OngletModeration> createState() => _EtatModeration();
}

class _EtatModeration extends State<OngletModeration> {
  String _etat = modAModerer;

  Future<void> _decider(BuildContext ctx, ContexteEcran c, QualCommentaire x, String decision) async {
    String? motif;
    if (decision == modMasque) {
      motif = await confirmerAvecMotif(ctx, titre: 'Masquer ce commentaire', message: 'Il disparaît des rapports et des impressions ; il reste consultable ici. Dites pourquoi (propos injurieux, donnée nominative, hors sujet…).', libelleOk: 'Masquer', motifObligatoire: false);
      if (motif == null) return;
    }
    final r = satisfactionPoste(c).moderer(x.reponseId, x.code, decision, motif: motif);
    if (!ctx.mounted) return;
    if (r['ok'] != true) {
      ToastsSigh.afficher(ctx, '${r['motif']}', type: TypeToast.erreur, detail: '${r['geste']}');
      return;
    }
    ToastsSigh.afficher(ctx, decision == modPublie ? 'Commentaire publié.' : 'Commentaire masqué.', type: TypeToast.succes);
  }

  @override
  Widget build(BuildContext context) {
    final c = ContexteEcran.of(context);
    final p = satisfactionPoste(c);
    final tous = p.commentaires();
    final peut = gestePeutEcran(c, gesteQualiteModerer);
    final file = qualFileModeration(tous, etat: _etat);
    int n(String e) => tous.where((x) => x.etat == e).length;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      KpiGrilleSigh(kpis: [
        KpiSigh(libelle: 'À modérer', valeur: nombre(n(modAModerer)), icone: LucideIcons.hourglass, ton: n(modAModerer) > 0 ? TonSigh.attention : TonSigh.succes),
        KpiSigh(libelle: 'Publiés', valeur: nombre(n(modPublie)), icone: LucideIcons.circleCheck, ton: TonSigh.succes),
        KpiSigh(libelle: 'Masqués', valeur: nombre(n(modMasque)), icone: LucideIcons.eyeOff, ton: TonSigh.neutre),
      ]),
      const SizedBox(height: 12),
      Wrap(spacing: 8, children: [
        for (final e in [modAModerer, modPublie, modMasque])
          BoutonSigh(
              key: Key('qual:moderation:filtre:$e'),
              libelle: libellesModeration[e]!,
              taille: TailleBouton.sm,
              variante: _etat == e ? VarianteBouton.primaire : VarianteBouton.secondaire,
              onPressed: () => setState(() => _etat = e)),
      ]),
      const SizedBox(height: 12),
      NoteSigh(
          peut
              ? 'Un commentaire n’entre dans un rapport ou une impression qu’une fois PUBLIÉ. Masquer exige un motif ; rien n’est supprimé.'
              : 'Lecture seule : la modération est réservée aux rôles qui détiennent le droit « Modérer les commentaires de satisfaction » (fiche de droits du rôle).',
          icone: LucideIcons.shieldCheck),
      const SizedBox(height: 12),
      TableauSigh(
          titre: '${libellesModeration[_etat]} (${nombre(file.length)})',
          taillePage: 10,
          nomExport: 'moderation-commentaires',
          lignes: [
            for (final x in file)
              {'id': '${x.reponseId}|${x.code}', 'date': x.date, 'point': x.point?.libelle ?? '—', 'texte': x.texte, 'motif': x.motif ?? '', 'par': x.par ?? ''}
          ],
          colonnes: [
            const ColonneTableau(cle: 'date', libelle: 'Date', sansCoupure: true),
            const ColonneTableau(cle: 'point', libelle: 'Point'),
            ColonneTableau(cle: 'texte', libelle: 'Commentaire', rendu: (_, r) => Text('« ${r['texte']} »', style: _corps())),
            if (_etat == modMasque) const ColonneTableau(cle: 'motif', libelle: 'Motif du masquage'),
            if (_etat != modAModerer) const ColonneTableau(cle: 'par', libelle: 'Décidé par'),
          ],
          actionsLigne: (ctx, r) {
            if (!peut) return const [];
            final x = file.firstWhere((k) => '${k.reponseId}|${k.code}' == r['id']);
            return [
              if (x.etat != modPublie) BoutonIcone(icone: LucideIcons.circleCheck, libelle: 'Publier ce commentaire', onPressed: () => _decider(ctx, c, x, modPublie)),
              if (x.etat != modMasque) BoutonIcone(icone: LucideIcons.eyeOff, libelle: 'Masquer ce commentaire', onPressed: () => _decider(ctx, c, x, modMasque)),
            ];
          }),
    ]);
  }
}

// ------------------------------------------------------------------------------------------------------------------------------------------
// Onglet « Appréciation du personnel »
// ------------------------------------------------------------------------------------------------------------------------------------------

class OngletAppreciationPersonnel extends StatelessWidget {
  const OngletAppreciationPersonnel({super.key});

  @override
  Widget build(BuildContext context) {
    final c = ContexteEcran.of(context);
    final p = satisfactionPoste(c);
    final enq = p.enquetePersonnel();
    final a = p.appreciation();
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      NoteSigh(
          'Collecte DISTINCTE de la satisfaction des patients : une appréciation par catégorie du personnel (réglée en base), jamais un nom, jamais un texte libre. Règle « ${QualAppreciationPersonnel.codeRegle} » : une catégorie de moins de ${p.effectifMinimal()} réponses n’est jamais détaillée (plancher : $qualEffectifMinimalPlancher).',
          icone: LucideIcons.users),
      const SizedBox(height: 12),
      if (enq == null) ...[
        // Direction, 01/12/2026 : le bouton de création est DANS l'état vide, centré, qui remplit la hauteur restante.
        CorpsVideSigh('Aucun questionnaire d’appréciation du personnel.',
            icone: LucideIcons.clipboardList,
            indice: 'Créez le questionnaire : une appréciation par catégorie du personnel, proposée à la validation de la Direction.',
            action: c.droit.editer
                ? BoutonSigh(
                    libelle: 'Créer le questionnaire d’appréciation du personnel',
                    icone: LucideIcons.plus,
                    onPressed: () {
                      final r = p.creerEnquetePersonnel();
                      ToastsSigh.afficher(context, r['ok'] == true ? 'Questionnaire créé : proposition à valider par la Direction, à recueillir à l’écran des enquêtes.' : '${r['motif']}',
                          type: r['ok'] == true ? TypeToast.succes : TypeToast.erreur);
                    })
                : null),
      ] else ...[
        if (enq['aValider'] == true) const NoteSigh('Le questionnaire est une proposition à valider par la Direction.', ton: TonSigh.attention, icone: LucideIcons.circleHelp),
        const SizedBox(height: 12),
        if (a != null) _CartePersonnel(a),
      ],
    ]);
  }
}
